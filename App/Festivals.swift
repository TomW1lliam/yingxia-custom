import SwiftUI
import TVCore

/// Styling only. Holiday feeds may determine colors, decorations and dates, never
/// add promotional tabs, start music, open activities or import subscriptions.
@MainActor @Observable final class Festivals {
    static let shared = Festivals()
    private(set) var current: FestivalFeed.Festival?
    var enabled: Bool {
        didSet { defaults.set(enabled, forKey: "festivals.enabled"); refresh() }
    }
    private var savedDressesUp: Bool?
    var dressesUp: Bool {
        get { savedDressesUp ?? (current?.appTheme?.worn(on: build.platform) ?? true) }
        set {
            savedDressesUp = newValue
            defaults.set(newValue, forKey: "festivals.dressUp")
            if newValue { ColorThemes.shared.allowHoliday() }
            apply()
        }
    }
    var dressedStyle: FestivalFeed.Style? { dressesUp ? current?.style : nil }
    func drawsOrnaments(_ theme: ColorTheme) -> Bool {
        guard ColorThemes.shared.holiday == theme, let current else { return true }
        return current.appTheme?.ornaments != false
    }
    private(set) var testsLocally = false
    private var celebrated: Set<String> = []
    private var feed: FestivalFeed
    private let cache: FeedCache<FestivalFeed>
    private let build: MessageFeed.Build
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, bundle: Bundle = .main) {
        self.defaults = defaults
        var address = FestivalFeed.address
        #if DEBUG
        if let value = defaults.string(forKey: "qaFestivalFeed"), let url = URL(string: value) {
            address = url; testsLocally = true
        }
        #endif
        build = .app(defaults: defaults, bundle: bundle)
        cache = FeedCache(name: "festivals", address: address, empty: FestivalFeed(festivals: []), defaults: defaults)
        feed = cache.feed
        enabled = defaults.object(forKey: "festivals.enabled") as? Bool ?? true
        savedDressesUp = defaults.object(forKey: "festivals.dressUp") as? Bool
        refresh()
    }

    var placement: FestivalPlacement { get { .off } set {} }
    var shelf: FestivalFeed.Festival? { nil }
    var tab: HolidayTab.Place? { nil }
    var isNew: Bool { false }
    let activities: [FestivalFeed.WebTab] = []
    func activity(in section: AppSection) -> FestivalFeed.WebTab? { nil }
    func isShown(_ activity: FestivalFeed.WebTab) -> Bool { false }
    func show(_ activity: FestivalFeed.WebTab, _ shown: Bool) {}
    func isNew(_ section: AppSection) -> Bool { false }
    func markOpened(_ festival: FestivalFeed.Festival) {}
    func markOpened(_ activity: FestivalFeed.WebTab) {}
    func keepActivityPlaces(from before: [AppSection], to after: [AppSection]) {}
    func hideShelf() {}
    func placing(_ sections: [AppSection]) -> [AppSection] {
        sections.filter { $0 != .festival && !AppSection.activities.contains($0) }
    }
    #if os(iOS)
    func placing(_ tabs: PhoneTabs, slots: Int) -> PhoneTabs {
        PhoneTabs(bar: placing(tabs.bar), more: placing(tabs.more), trimmed: tabs.trimmed)
    }
    #endif

    func celebrates(_ festival: FestivalFeed.Festival) -> Bool {
        guard dressesUp, festival.appTheme?.snowfall != false, !celebrated.contains(festival.id) else { return false }
        celebrated.insert(festival.id)
        return true
    }

    func check(force: Bool = false) async {
        await cache.check(force: force)
        if feed != cache.feed { feed = cache.feed }
        refresh()
    }

    private func refresh() {
        AppSection.shownActivities.withLock { $0 = [] }
        let next = enabled ? feed.current(for: build) : nil
        current = next
        apply()
    }

    private func apply() {
        ColorThemes.shared.wear(dressedStyle.map(ColorTheme.init), festival: current?.id)
    }
}

/// A website feed kept in defaults with the validator it came with, asked again at most every quarter hour; unchanged,
/// the answer is a 304 without a body. Messages and holidays both read theirs this way.
@MainActor final class FeedCache<Feed: Codable & Sendable & Equatable> {
    private(set) var feed: Feed
    private let name: String
    private let address: URL
    private let defaults: UserDefaults
    private var checking = false
    private var lastChecked: Date?
    private static var interval: TimeInterval { 15 * 60 }

    /// `name` prefixes the defaults keys ("messages" keeps the keys messages always had).
    init(name: String, address: URL, empty: Feed, defaults: UserDefaults) {
        self.name = name; self.address = address; self.defaults = defaults
        feed = defaults.data(forKey: "\(name).feed").flatMap { try? JSONDecoder().decode(Feed.self, from: $0) } ?? empty
        lastChecked = defaults.object(forKey: "\(name).lastChecked") as? Date
    }

    func check(force: Bool = false) async {
        guard !checking else { return }
        if !force, let lastChecked, Date().timeIntervalSince(lastChecked) < Self.interval { return }
        checking = true
        defer { checking = false }
        do {
            // The validator only counts with the saved copy it names.
            let known = defaults.data(forKey: "\(name).feed") == nil ? nil
                : defaults.data(forKey: "\(name).validator").flatMap { try? JSONDecoder().decode(MessageFeed.Validator.self, from: $0) }
            if case .changed(let fetched, let validator) = try await FeedFile<Feed>.fetch(address, ifChangedFrom: known, session: .shared) {
                feed = fetched
                defaults.set(try? JSONEncoder().encode(fetched), forKey: "\(name).feed")
                defaults.set(try? JSONEncoder().encode(validator), forKey: "\(name).validator")
            }
            lastChecked = Date()
            defaults.set(lastChecked, forKey: "\(name).lastChecked")
        } catch {
            Diagnostics.shared.record(.warning, name, "\(name).json check failed: \(error.localizedDescription)")
        }
    }
}

extension MessageFeed.Build {
    /// This app, as a feed entry aims at it.
    @MainActor static func app(defaults: UserDefaults = .standard, bundle: Bundle = .main) -> Self {
        var version = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        var number = Int(bundle.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
        #if DEBUG
        // QA: `-qaVersion 1.7.7` and `-qaBuild 27` pretend to be another build.
        if let value = defaults.string(forKey: "qaVersion") { version = value }
        if defaults.object(forKey: "qaBuild") != nil { number = defaults.integer(forKey: "qaBuild") }
        #endif
        return Self(appStore: Distribution.isAppStore, version: version, number: number)
    }
}

extension FestivalFeed.Style {
    /// The holiday's Kubai artwork, the first one moving (Assets.xcassets/Kubai).
    var icons: [String] {
        switch self {
        case .christmas: ["k-tree-pine-green", "k-gift-red", "k-snowman-blue", "k-snowflake-cyan"]
        case .newYear: ["k-party-popper-amber", "k-rocket-pink", "k-sparkles-indigo", "k-bell-ring-amber"]
        case .springFestival: ["k-flame-red", "k-gift-red", "k-bell-ring-amber", "k-rocket-pink"]
        }
    }
}

/// Settings › Color Theme › Holiday Page: a tab of its own, first or last; in More; a row on Watch Now; or nowhere.
/// Dragging the Holidays tab in Edit Tab Bar sets this too.
enum FestivalPlacement: String, CaseIterable, Identifiable {
    case first, last, more, watchNow, off
    var id: String { rawValue }
    /// Its page's place among the sections; nil when it isn't one of them.
    var tab: HolidayTab.Place? {
        switch self {
        case .first: .first
        case .last: .last
        case .more: .more
        case .watchNow, .off: nil
        }
    }
    /// Until the viewer picks one: More, or the end of the sidebar where there is no More.
    static var usual: FestivalPlacement { offered.contains(.more) ? .more : .last }
    var title: String {
        switch self {
        case .first: L10n.text("First Tab")
        case .last: L10n.text("Last Tab")
        case .more: L10n.text("In More")
        case .watchNow: L10n.text("On Watch Now")
        case .off: L10n.text("Off")
        }
    }
    /// The places this device has: only iPhone and iPad have More.
    static var offered: [FestivalPlacement] {
        #if os(iOS)
        allCases
        #else
        allCases.filter { $0 != .more }
        #endif
    }
    var next: FestivalPlacement { Self.offered[((Self.offered.firstIndex(of: self) ?? 0) + 1) % Self.offered.count] }
}
