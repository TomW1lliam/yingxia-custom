import Foundation
import Observation
import TVCore

/// Custom player never reports watched titles to a community service.
actor WatchAudienceReporter {
    static let shared = WatchAudienceReporter()
    typealias Resolver = @Sendable (TraktPlayback) async -> TraktScrobble.Item?
    static let minimumProgress = 2.0
    static let interval: TimeInterval = 120
    init(resolve: @escaping Resolver = { _ in nil }) {}
    nonisolated func report(_ playback: TraktPlayback, progress: Double, final: Bool) {}
}

/// Compatibility for legacy catalog views; no fetch, no restoration of cached viewer identities or numbers.
@MainActor final class AudienceStore {
    static let shared = AudienceStore()
    static let keptLimit = 120
    static let freshFor: TimeInterval = 300
    @Observable final class Entry {
        var summary: Audience.Summary? { get { nil } set {} }
    }
    init() { AnswerCache.shared.remove(AnswerCache.key("audience", "summaries")) }
    func entry(_ work: String) -> Entry { Entry() }
    func want(_ work: String) {}
    func forget(_ work: String) {}
}

/// Matching Douban to TMDB still serves film-detail navigation, independently of viewer data.
@MainActor final class DoubanMatchStore {
    static let shared = DoubanMatchStore()

    @Observable final class Entry {
        var match: TMDBMatch.SearchResult?
        /// The Worker answered: `match` is the title, or nil when TMDB has none that fits.
        var known = false
    }

    /// The Worker looks a few new titles up each request: those left are asked about again, a moment apart.
    private static let retries = 6
    private var entries: [String: Entry] = [:]
    private var asked: Set<String> = []
    private var wanted: [DoubanCatalog.Item] = []
    private var flush: Task<Void, Never>?

    func entry(_ id: String) -> Entry {
        if let entry = entries[id] { return entry }
        let entry = Entry()
        entries[id] = entry
        return entry
    }

    /// A Douban cover is on screen: its TMDB title comes with the next batch unless it is known or on its way.
    func want(_ item: DoubanCatalog.Item) {
        guard !asked.contains(item.id) else { return }
        asked.insert(item.id)
        wanted.append(item)
        guard flush == nil else { return }
        flush = Task { [weak self] in
            // A moment for the rest of the row to ask too: one request for the row.
            try? await Task.sleep(for: .milliseconds(200))
            await self?.run()
        }
    }

    private func run() async {
        var retried = 0
        while !wanted.isEmpty {
            let batch = Array(wanted.prefix(DoubanCatalog.matchesPerRequest))
            wanted.removeFirst(batch.count)
            do {
                let found = try await DoubanCatalog.tmdbMatches(batch)
                for (id, match) in found.matches {
                    let entry = entry(id)
                    if entry.match != match { entry.match = match }
                    entry.known = true
                }
                let pending = batch.filter { found.pending.contains($0.id) }
                guard !pending.isEmpty else { continue }
                if retried < Self.retries {
                    retried += 1
                    wanted += pending
                    try? await Task.sleep(for: .seconds(1.5))
                } else {
                    for item in pending { asked.remove(item.id) }
                }
            } catch {
                // Asked again when the cover next appears.
                for item in batch { asked.remove(item.id) }
            }
        }
        flush = nil
    }
}
