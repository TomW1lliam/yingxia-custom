import Foundation

/// Group explicitly identified shares without inventing plugin identifiers or URLs.
public struct CloudShareCatalogResult: Sendable {
    public let groups: [CloudShareGroup]
    private let entries: [CloudShareResource: Video]

    public init?(entries: [Video]) {
        // Some catalogs return a list of resources; others place multiple share
        // URLs inside one result's play list. Keep the original player parameters.
        let candidates = entries.map(Self.resources)
        guard candidates.allSatisfy({ !$0.isEmpty }) else { return nil }
        let flattened = candidates.flatMap { $0 }
        guard let groups = CloudShareResults.groups(flattened.map { Optional($0.resource) }) else { return nil }
        self.groups = groups
        var indexed: [CloudShareResource: Video] = [:]
        for pair in flattened where indexed[pair.resource] == nil { indexed[pair.resource] = pair.video }
        self.entries = indexed
    }

    private typealias Candidate = (resource: CloudShareResource, video: Video)

    private static func resources(_ video: Video) -> [Candidate] {
        guard video.action == nil else { return [] }
        if let resource = CloudShareResource(id: video.id, title: video.name, shareURL: video.id, updated: video.updatedAt) {
            return [(resource, video)]
        }
        if video.episodes.count == 1, let episode = video.episodes.first,
           let resource = CloudShareResource(id: video.id, title: video.name, shareURL: episode.address, updated: video.updatedAt) {
            return [(resource, video)]
        }
        // Only split when every entry is an actual share URL and the names are
        // not an ordinary numbered episode collection. Other playback is unchanged.
        guard video.episodes.count > 1, !video.isFolder,
              video.episodes.allSatisfy({ CloudShareProvider.recognize($0.address) != nil }),
              !video.episodes.allSatisfy({ isNumberedEpisode($0.name) }) else { return [] }
        return video.episodes.enumerated().compactMap { index, episode in
            let name = episode.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let resource = CloudShareResource(id: video.id + "|share|" + String(index),
                                                    title: name.isEmpty ? video.name : name, shareURL: episode.address) else { return nil }
            // UI identity is local; preserve the original catalog video ID, episode
            // ID, flag and address for the original source to resolve the selection.
            let selected = Video(id: video.id, name: resource.title, poster: video.poster,
                                 posterHeaders: video.posterHeaders, year: video.year,
                                 remarks: video.remarks, synopsis: video.synopsis, episodes: [episode],
                                 category: video.category, credits: video.credits, doubanID: video.doubanID,
                                 tagIDs: video.tagIDs, durationMinutes: video.durationMinutes)
            return (resource, selected)
        }
    }

    private static func isNumberedEpisode(_ name: String) -> Bool {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return value.range(of: #"^(?:第[0-9一二三四五六七八九十百]+[集话期]|ep[ ._-]*[0-9]+|e[0-9]+|s[0-9]+e[0-9]+|[0-9]+)$"#,
                           options: .regularExpression) != nil
    }

    public func video(for resource: CloudShareResource) -> Video? { entries[resource] }
}
