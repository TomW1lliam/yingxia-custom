import SwiftUI
import TVCore

#if !os(tvOS)
/// One tap from Watch Now to the existing followed-series calendar (#7166). The classic and cover-led pages share it,
/// so changing an iPad's window width or loading the first subscription never hides the shortcut.
struct WatchNowFollowingLink: View {
    var body: some View {
        RouteLink { DiscoverFollowingView() } label: {
            MenuIcon.toolbarImage("calendar").foregroundStyle(.primary)
        }
        .help(L10n.text("Following Calendar"))
        .accessibilityLabel(L10n.text("Following Calendar"))
        .accessibilityIdentifier("home.followingCalendar")
    }
}
#endif

#if os(iOS)
private struct TabletHistoryResumeLink<Label: View>: View {
    @Environment(Store.self) private var store
    let entry: PlaybackHistoryEntry
    @ViewBuilder let label: () -> Label
    var body: some View {
        if WatchPage.playsOnPad, let client = store.historyClient(entry), !store.resumesInMusicPlayer(entry, client: client) {
            RouteLink { VideoDetailView(video: entry.listVideo, client: client, resume: entry) } label: { label() }
        } else {
            Button { store.resume(entry) } label: { label() }
        }
    }
}
/// An artwork identity includes its profile and request, so a returning tab can reuse the
/// exact picture but cannot show a previous title's or previous profile's cached colour.
struct WatchArtworkKey: Equatable {
    let profile: String
    let id: String
    let poster: URL?
    let headers: [String: String]

    @MainActor static func vod(_ entry: PlaybackHistoryEntry?, store: Store) -> Self? {
        guard let entry else { return nil }
        return Self(profile: String(describing: store.profile.id), id: entry.id,
                    poster: entry.context.poster, headers: entry.context.posterHeaders ?? [:])
    }

    @MainActor static func live(_ store: Store) -> Self {
        let channel = store.recentLive.first?.channel
        // Use the same standalone logo resource as ChannelLogo, not the stream's authentication headers.
        return Self(profile: String(describing: store.profile.id),
                    id: channel?.id ?? store.liveSources.first?.id ?? "live",
                    poster: channel?.logo, headers: [:])
    }
}

/// Choose the higher-contrast foreground against the actual RGB colour, including
/// mid-tone posters. Keep secondary and tertiary labels at least 4.5:1 (WCAG).
struct WatchInkContrast {
    let light: Bool
    let secondaryOpacity: Double
    let tertiaryOpacity: Double

    init(red: Double, green: Double, blue: Double) {
        let background = Self.luminance(red, green, blue)
        let light = 1.05 / (background + 0.05) >= (background + 0.05) / 0.05
        self.light = light
        let ink = light ? 1.0 : 0.0
        func opacity(_ preferred: Double) -> Double {
            let mixed = Self.luminance(red * (1 - preferred) + ink * preferred,
                                       green * (1 - preferred) + ink * preferred,
                                       blue * (1 - preferred) + ink * preferred)
            let ratio = (max(mixed, background) + 0.05) / (min(mixed, background) + 0.05)
            return ratio >= 4.5 ? preferred : 1
        }
        secondaryOpacity = opacity(0.86)
        tertiaryOpacity = opacity(0.76)
    }

    static func luminance(_ red: Double, _ green: Double, _ blue: Double) -> Double {
        func linear(_ s: Double) -> Double { s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
        return linear(red) * 0.2126 + linear(green) * 0.7152 + linear(blue) * 0.0722
    }
}

private struct WatchArtworkRequest: Equatable {
    let key: WatchArtworkKey?
    let enabled: Bool
}

/// Owned by RootView, not a tab's disposable view state. At most one actual hero and two
/// palettes are held; the painter also has its existing bounded cache.
@MainActor @Observable final class UnifiedWatchAppearance {
    var hero: (key: WatchArtworkKey, paint: DiscoverPaint)?
    var vodTint: (key: WatchArtworkKey, tint: DiscoverTint)?
    var liveTint: (key: WatchArtworkKey, tint: DiscoverTint)?

    /// A quiet, deterministic pure colour while a never-seen cover is loading (or a live
    /// channel has no logo). No request for a playlist or video is made to derive a colour.
    static func fallback(_ key: WatchArtworkKey, dark: Bool) -> DiscoverTint {
        let hash = key.id.utf8.reduce(UInt64(2166136261)) { ($0 ^ UInt64($1)) &* 16777619 }
        let colours: [(Double, Double, Double)] = dark
            ? [(0.16, 0.22, 0.25), (0.22, 0.19, 0.26), (0.19, 0.23, 0.20), (0.26, 0.21, 0.18)]
            : [(0.84, 0.90, 0.93), (0.91, 0.86, 0.94), (0.87, 0.92, 0.86), (0.95, 0.90, 0.83)]
        let rgb = colours[Int(hash % UInt64(colours.count))]
        return DiscoverTint(red: rgb.0, green: rgb.1, blue: rgb.2)
    }
}

extension EnvironmentValues {
    @Entry var unifiedWatchAppearance: UnifiedWatchAppearance? = nil
}

/// Prepares the two independent palettes and the featured card outside TabView's pages.
/// These tasks change only with artwork identity/settings, never when the primary tab changes.
struct WatchAppearancePreparation: ViewModifier {
    @Environment(Store.self) private var store
    @StoredSetting(HomeHeroPosterPreference.key) private var showsHomeHeroPoster = HomeHeroPosterPreference.standard
    @StoredSetting(HeroTintPreference.key) private var usesPosterTint = HeroTintPreference.standard
    let appearance: UnifiedWatchAppearance

    @ViewBuilder func body(content: Content) -> some View {
        if PhoneTabs.usesGroupedIPad {
            let featured = store.continueWatching.first
            let vodKey = WatchArtworkKey.vod(featured, store: store)
            let liveKey = WatchArtworkKey.live(store)
            let heroRequest = WatchArtworkRequest(key: vodKey, enabled: showsHomeHeroPoster && store.watchNowLayout.shows(HomeSection.continueWatching.rawValue))
            let vodRequest = WatchArtworkRequest(key: vodKey, enabled: usesPosterTint)
            let liveRequest = WatchArtworkRequest(key: liveKey, enabled: usesPosterTint)
            content
                .environment(\.unifiedWatchAppearance, appearance)
                .task(id: heroRequest) {
                    guard heroRequest.enabled, let key = heroRequest.key, let featured,
                          appearance.hero?.key != key else { return }
                    let loader = WatchNowHeroState()
                    await loader.load([featured], wide: true, enrich: true)
                    guard !Task.isCancelled, let paint = loader.paints[featured.id] else { return }
                    appearance.hero = (key, paint)
                }
                .task(id: vodRequest) {
                    guard vodRequest.enabled, let key = vodRequest.key, let featured,
                          appearance.vodTint?.key != key else { return }
                    let context = featured.context
                    if let poster = context.poster,
                       let result = await DiscoverPainter.shared.tint(poster, headers: context.posterHeaders ?? [:]) {
                        if !Task.isCancelled { appearance.vodTint = (key, result) }
                        return
                    }
                    // The pure colour never triggers a new metadata request.
                    let known = await WatchNowHeroState.knownDetails(context, cacheOnly: true)
                    if let poster = known?.heroPoster ?? known?.poster ?? known?.backdrop,
                       let result = await DiscoverPainter.shared.tint(poster), !Task.isCancelled {
                        appearance.vodTint = (key, result)
                    }
                }
                .task(id: liveRequest) {
                    guard liveRequest.enabled, appearance.liveTint?.key != liveKey,
                          let logo = liveKey.poster else { return }
                    if let result = await DiscoverPainter.shared.tint(logo), !Task.isCancelled {
                        appearance.liveTint = (liveKey, result)
                    }
                }
        } else { content }
    }
}

private struct UnifiedWatchScrollEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            // The native floating glass bar samples the continuous Watch canvas, not an opaque toolbar band.
            content.toolbarBackground(.hidden, for: .tabBar)
                .scrollEdgeEffectHidden(true, for: .top)
        } else { content }
    }
}

/// One primary Watch tab; these buttons select the original content pages without creating a nested tab bar.
struct UnifiedWatchPage: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var scheme
    @Environment(\.unifiedWatchAppearance) private var appearance
    @StoredSetting(HeroTintPreference.key) private var usesPosterTint = HeroTintPreference.standard
    private var featured: PlaybackHistoryEntry? {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return nil }
        return store.continueWatching.first
    }
    private var vodKey: WatchArtworkKey? { WatchArtworkKey.vod(featured, store: store) }
    private var paint: DiscoverPaint? { appearance?.hero?.key == vodKey ? appearance?.hero?.paint : nil }
    private var tintPaint: DiscoverTint? {
        guard usesPosterTint else { return nil }
        if store.watchPage == .live {
            let key = WatchArtworkKey.live(store)
            if let liveTint = appearance?.liveTint, liveTint.key == key { return liveTint.tint }
            return UnifiedWatchAppearance.fallback(key, dark: scheme == .dark)
        }
        guard let key = vodKey else { return nil }
        if let vodTint = appearance?.vodTint, vodTint.key == key { return vodTint.tint }
        if let paint { return DiscoverTint(red: paint.red, green: paint.green, blue: paint.blue) }
        return UnifiedWatchAppearance.fallback(key, dark: scheme == .dark)
    }

    private var contrast: WatchInkContrast? {
        tintPaint.map { WatchInkContrast(red: $0.red, green: $0.green, blue: $0.blue) }
    }
    private var primaryInk: Color { contrast.map { $0.light ? .white : .black } ?? .primary }
    private var secondaryInk: Color { contrast.map { primaryInk.opacity($0.secondaryOpacity) } ?? .secondary }
    private var accentInk: Color { contrast == nil ? Brand.accent : primaryInk }

    var body: some View {
        let ink = contrast
        let inkScheme: ColorScheme? = ink.map { $0.light ? .dark : .light }
        GeometryReader { proxy in
            if #available(iOS 26, *) {
                // Match Discover's full-bleed canvas; pad the controls back into the safe area,
                // so the native transparent tab and navigation bars remain unobstructed.
                ZStack(alignment: .top) {
                    canvas
                    pages.padding(.top, proxy.safeAreaInsets.top)
                }
                .ignoresSafeArea(edges: .top)
            } else {
                pages.background { canvas }
            }
        }
        .foregroundStyle(primaryInk, secondaryInk, ink.map { primaryInk.opacity($0.tertiaryOpacity) } ?? .secondary)
        .tint(accentInk)
        .environment(\.colorScheme, inkScheme ?? scheme)
        .barsColorScheme(inkScheme)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .modifier(UnifiedWatchScrollEdge())
        .accessibilityIdentifier("watch.unified")
    }

    private var canvas: some View {
        ZStack {
            if let tintPaint {
                tintPaint.color.ignoresSafeArea().allowsHitTesting(false)
            } else {
                Backdrop()
            }
        }
        .animation(.easeInOut(duration: 0.22), value: tintPaint)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var pages: some View {
        VStack(spacing: 0) {
            HStack(spacing: 22) {
                kind(.home, title: WatchNavigationLabels.onDemand)
                kind(.live, title: L10n.text("Live TV"))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, sizeClass == .compact ? 16 : 24)
            Group {
                if store.watchPage == .live { LiveView(embeddedInWatch: true) }
                else { HomeView(embeddedInWatch: true, sharedTabletPaint: paint) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func kind(_ section: AppSection, title: String) -> some View {
        let selected = store.watchPage == section
        return Button {
            if store.section != section { store.section = section }
        } label: {
            VStack(spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(selected ? accentInk : secondaryInk)
                    .frame(minHeight: 36)
                Capsule().fill(selected ? accentInk : Color.clear)
                    .frame(width: 26, height: 3)
            }
            .frame(minWidth: 64, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(section == .home ? "watch.onDemand" : "watch.live")
    }
}
#endif

struct HomeView: View {
    var embeddedInWatch = false
    #if os(iOS)
    var sharedTabletPaint: DiscoverPaint? = nil
    #endif
    @Environment(Store.self) private var store
    private var openSection = SectionOpener()
    private var openSourceSettings = SourceSettingsOpener()
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @StoredSetting(HomeHeroPosterPreference.key) private var showsHomeHeroPoster = HomeHeroPosterPreference.standard
    @StoredSetting(HeroTintPreference.key) private var usesPosterTint = HeroTintPreference.standard
    @State private var tabletHero = WatchNowHeroState()
    @State private var tabletChangingSource: PlaybackHistoryEntry?
    private var tablet: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var tabletFeatured: PlaybackHistoryEntry? {
        guard tablet, showsContinueWatching else { return nil }
        return store.continueWatching.first
    }
    private var tabletPaint: DiscoverPaint? {
        embeddedInWatch ? sharedTabletPaint : tabletFeatured.flatMap { tabletHero.paints[$0.id] }
    }
    #endif
    #if os(tvOS)
    @FocusState private var primaryFocused: Bool
    #endif
    /// The first frame is only the section placeholders. The source row is built on the next turn, so the page can appear before that layout.
    @State private var settled = false
    /// Whether the Watch Now "Clear history" button's confirmation is showing (#3520).
    @State private var confirmsClearHistory = false

    var body: some View {
        #if os(tvOS)
        if let config = store.subscription, settled {
            WatchNowTVPage(config: config, sections: shownSections)
                .historyDetailsDestination()
                // The tab sidebar already names this page; a second heading just repeats it.
                .toolbar(.hidden, for: .navigationBar)
                .overlay { if shownSections.isEmpty && noAddedRows { allHidden } }
        } else {
            classic
        }
        #elseif os(iOS)
        // iPhone retains its cover-led page; iPad uses the compact adaptive fused-history shelf at every width.
        if let config = store.subscription, settled, sizeClass == .compact, !tablet {
            WatchNowPhonePage(config: config, sections: shownSections, embeddedInWatch: embeddedInWatch)
                .historyDetailsDestination()
                .overlay { if shownSections.isEmpty && noAddedRows { allHidden } }
                // A liked song in Favorites plays from here (#1596): before iOS 26.1 there is no tab bar accessory, so
                // without the strip the tap showed nothing at all, not even a song that failed. Empty from 26.1.
                .musicPlayerInset()
        } else {
            classic
        }
        #else
        if let config = store.subscription, settled {
            WatchNowPhonePage(config: config, sections: shownSections)
                .historyDetailsDestination()
                .overlay { if shownSections.isEmpty && noAddedRows { allHidden } }
        } else {
            classic
        }
        #endif
    }

    /// The sections the profile has switched on (#3904 follow-up: each profile's own, like the order).
    private var shownSections: Set<HomeSection> {
        let layout = store.watchNowLayout
        // The comics and novels rows go with their own sections, which are away while nothing is subscribed there.
        let away = Set(store.hiddenSections)
        return Set(HomeSection.allCases.filter {
            layout.shows($0.rawValue) && !(embeddedInWatch && $0 == .liveTV)
                && !($0 == .mangaFavorites && away.contains(.manga)) && !($0 == .novelFavorites && away.contains(.novels))
        })
    }
    private var noAddedRows: Bool {
        guard let config = store.subscription else { return true }
        return store.watchNowRows(config, shown: []).isEmpty
    }
    private var showsContinueWatching: Bool { store.watchNowLayout.shows(HomeSection.continueWatching.rawValue) }
    private var showsPinnedSources: Bool { store.watchNowLayout.shows(HomeSection.pinnedSources.rawValue) }
    private var showsRecommendations: Bool { store.watchNowLayout.shows(HomeSection.recommendations.rawValue) }
    private var showsFavorites: Bool { store.watchNowLayout.shows(HomeSection.favorites.rawValue) }
    private var showsMangaFavorites: Bool { shownSections.contains(.mangaFavorites) }
    private var showsNovelFavorites: Bool { shownSections.contains(.novelFavorites) }
    private var showsLiveTV: Bool { shownSections.contains(.liveTV) }

    private var classic: some View {
        // The column width, not the placeholders' own width. A row of fixed cards is wider than the
        // detail column and NavigationSplitView then gives it that width, crushing the sidebar.
        GeometryReader { proxy in
            ScrollViewReader { reader in
                ScrollView {
                    Group {
                        if let config = store.subscription, !embeddedInWatch, !settled, showsPlaceholder(config) {
                            placeholders(config)
                        } else {
                            sections(width: proxy.size.width)
                        }
                    }
                    .pageContainer()
                    .frame(width: proxy.size.width, alignment: .top)
                }
                #if DEBUG
                .task { if let target = QALaunch.scrollTarget { try? await Task.sleep(for: .seconds(8)); reader.scrollTo(target, anchor: .bottom) } }
                #endif
            }
        }
        #if os(iOS)
        .background(alignment: .top) {
            if tablet, !embeddedInWatch, usesPosterTint, let paint = tabletPaint {
                paint.color.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .task(id: "\(tabletFeatured?.id ?? "")|\(showsHomeHeroPoster)|\(usesPosterTint)") {
            guard tablet, !embeddedInWatch, showsHomeHeroPoster || usesPosterTint, let entry = tabletFeatured else {
                tabletHero = WatchNowHeroState()
                return
            }
            // Retain only the current title locally; the shared painter owns a bounded reusable cache.
            tabletHero = WatchNowHeroState()
            await tabletHero.load([entry], wide: true, enrich: showsHomeHeroPoster)
        }
        #endif
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            #if os(iOS)
            if !embeddedInWatch || !tablet { Backdrop() }
            #else
            Backdrop()
            #endif
        }
        .festivalCelebration()
        .alert(L10n.text("Remove selected history and its cached content?"), isPresented: $confirmsClearHistory) {
            Button(L10n.text("Remove from history"), role: .destructive) {
                store.removeHistory(Set(store.visibleHistory.map(\.id)))
            }.accessibilityIdentifier("history.confirmDelete")
            Button(L10n.text("Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.text("Removing a title also clears its cached content and skip times."))
        }
        .historyDetailsDestination()
        .task {
            // Yield so this navigation paints the placeholders before the source row and posters are laid out.
            await Task.yield()
            guard !Task.isCancelled else { return }
            settled = true
        }
        #if os(tvOS)
        // The tab sidebar already names this page; a second heading just repeats it.
        .toolbar(.hidden, for: .navigationBar)
        #elseif os(macOS)
        // As Discover: no title and no toolbar band, so the toolbar's buttons float over the page.
        .navigationTitle("")
        .bandlessToolbar()
        #else
        .screenTitle(embeddedInWatch ? "" : AppSection.home.title)
        #endif
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        #if !os(tvOS)
        // The classic page's Edit Watch Now sits at its foot too; the same top-right entry as the phone page
        // and Discover, so hiding sections never strands the way back (#7378, #7877).
        .toolbar {
            // Quick search from Watch Now (#2830), as on the phone page: Global Search streams results
            // in source by source with progress while the rest keep searching.
            ToolbarItem(placement: .primaryAction) {
                Button { store.openSearch(from: .home) } label: { MenuIcon.toolbarImage("magnifyingglass").foregroundStyle(.primary) }
                    .help(L10n.text("Search"))
                    .accessibilityLabel(L10n.text("Search"))
                    .accessibilityIdentifier("home.search")
            }
            ToolbarItem(placement: .primaryAction) {
                WatchNowFollowingLink()
            }
            ToolbarItem(placement: .primaryAction) {
                RouteLink { WatchNowEditor() } label: { MenuIcon.editWatchNow.foregroundStyle(.primary) }
                    .accessibilityLabel(embeddedInWatch ? WatchNavigationLabels.editOnDemand : L10n.text("Edit Watch Now"))
                    .accessibilityIdentifier("home.editToolbar")
            }
        }
        #endif
    }

    /// A section that will be on the page once it is built. Empty data is skipped so a placeholder does not appear and then vanish.
    private func showsPlaceholder(_ config: Subscription) -> Bool {
        (showsContinueWatching && !store.continueWatching.isEmpty)
            || (showsPinnedSources && !store.pinnedSources.isEmpty)
            || showsRecommendations
            || (showsFavorites && !store.homeFavorites.isEmpty)
            || (showsMangaFavorites && !MangaStore.shared.favorites.isEmpty)
            || (showsNovelFavorites && !NovelLibrary.shown(NovelStore.shared.shelf).isEmpty)
            || (showsLiveTV && !store.liveSources.isEmpty)
    }

    @ViewBuilder private func sections(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            if let config = store.subscription {
                #if !os(tvOS)
                // A holiday's greeting and picks lead the rows while it lasts (inside this page's own margins).
                FestivalShelf(gutter: 0)
                #endif
                // In the viewer's order, with the sources they added (#3808).
                ForEach(store.watchNowRows(config, shown: shownSections)) { row in
                    switch row {
                    case .section(let section): classicSection(section, config, width: width)
                    case .source(let site): WatchNowClassicSourceRow(site: site, config: config)
                    case .custom(let site, let custom): WatchNowCustomRow(site: site, custom: custom, config: config, classic: true)
                    }
                }
                if !(showsContinueWatching || showsPinnedSources || showsRecommendations || showsFavorites
                     || showsMangaFavorites || showsNovelFavorites || showsLiveTV),
                   noAddedRows { allHidden }
                WatchNowEditButton()
            } else {
                if showsContinueWatching, !store.continueWatching.isEmpty { continueWatching(store.continueWatching, width: width) }
                welcome
            }
        }
    }

    @ViewBuilder private func classicSection(_ section: HomeSection, _ config: Subscription, width: CGFloat) -> some View {
        switch section {
        case .upNext: EmptyView()
        case .continueWatching:
            if !store.continueWatching.isEmpty { continueWatching(store.continueWatching, width: width) }
        case .pinnedSources:
            if store.orderedSites(config).contains(where: { store.pinnedSources.contains($0, origin: config.origin) }) { pinnedSources(config) }
        case .recommendations: RecommendationsView(config: config, groupedWatch: embeddedInWatch)
        case .favorites:
            if !store.homeFavorites.isEmpty { favorites }
        case .mangaFavorites:
            if !MangaStore.shared.favorites.isEmpty { mangaFavorites }
        case .novelFavorites:
            if !NovelLibrary.shown(NovelStore.shared.shelf).isEmpty { novelFavorites }
        case .liveTV:
            if !store.liveSources.isEmpty { playlists(config).id("live") }
        }
    }

    /// The iPad's grid shows Bilibili's videos as 16:9 tiles. Only the viewer's saved pick is read: this is the first frame.
    private var expectsVideoTiles: Bool {
        #if os(iOS)
        sizeClass != .compact && Profiles.shared.currentDefaults.string(forKey: RecommendationSource.key) == Bilibili.siteKey
        #else
        false
        #endif
    }

    private func placeholders(_ config: Subscription) -> some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            if showsContinueWatching, !store.continueWatching.isEmpty {
                loadingSection(HomeSection.continueWatching.title, action: { openSection(.history) }) { cardRow }
            }
            if showsPinnedSources, !store.pinnedSources.isEmpty {
                loadingSection(HomeSection.pinnedSources.title, action: { openSection(.sites) }) { cardRow }
            }
            if showsRecommendations {
                VStack(alignment: .leading, spacing: 16) {
                    ChipSkeletonRow()
                    PosterSkeletonGrid(landscape: expectsVideoTiles)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.text("Loading…"))
            }
            if showsFavorites, !store.homeFavorites.isEmpty {
                loadingSection(HomeSection.favorites.title, action: { openSection(.favorites) }) { cardRow }
            }
            if showsMangaFavorites, !MangaStore.shared.favorites.isEmpty {
                loadingSection(HomeSection.mangaFavorites.title, action: { openSection(.manga) }) { cardRow }
            }
            if showsNovelFavorites, !NovelLibrary.shown(NovelStore.shared.shelf).isEmpty {
                loadingSection(HomeSection.novelFavorites.title, action: { openSection(.novels) }) { cardRow }
            }
            if showsLiveTV, !store.liveSources.isEmpty {
                loadingSection(HomeSection.liveTV.title, action: { openSection(.live) }) { ChannelSkeletonGrid(count: 3) }
            }
        }
    }

    private func loadingSection<Content: View>(_ title: String, action: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Layout.headerSpacing) {
            SectionHeader(title: title, action: action)
            content()
        }
    }

    private var cardRow: some View {
        HStack(spacing: Layout.cardSpacing) {
            ForEach(0..<4, id: \.self) { _ in
                SkeletonBlock(cornerRadius: 16)
                    .frame(maxWidth: .infinity)
                    .frame(height: 92)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Welcome

    /// First run: one clear action, a way to bring your own URL, and artwork so the empty
    /// screen reads as an invitation rather than a missing page.
    private var welcome: some View {
        HStack(alignment: .center, spacing: welcomeInset > 0 ? 40 : Layout.gutter) {
            welcomeCopy.frame(maxWidth: .infinity, alignment: .leading)
            if showsPosterWall {
                PosterWall().frame(maxWidth: .infinity).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, welcomeInset)
        .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height * 0.82 }
        #if os(tvOS)
        // Moving right out of the sidebar lands on the primary action, not the secondary one.
        .defaultFocus($primaryFocused, true, priority: .userInitiated)
        #endif
    }

    /// The welcome's title size. On an iPad or iPhone Duo's inner display (regular width) a phone's 34 pt title and
    /// the page's 16 pt margin left the copy small and pressed against the edge of a large, empty screen.
    private var heroTitle: CGFloat {
        #if os(iOS)
        sizeClass == .regular ? 52 : Layout.heroTitle
        #else
        Layout.heroTitle
        #endif
    }

    private var welcomeInset: CGFloat {
        #if os(iOS)
        sizeClass == .regular ? 48 : 0
        #else
        0
        #endif
    }

    private var welcomeCopy: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                // The mark putting itself together, lined up with the text below (its blades sit inside its square).
                GatherMark().frame(width: heroTitle * 1.4, height: heroTitle * 1.4).padding(.leading, -heroTitle * 0.17)
                Text(L10n.text("Yingxia")).font(.title3.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(.bottom, 32)
            Text(L10n.text("Your cinema,\non every screen."))
                .font(.system(size: heroTitle, weight: .bold, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 18)
            Text(L10n.text("Connect your subscription to watch on Mac, iPhone, iPad, and Apple TV."))
                .font(.title3).foregroundStyle(.secondary)
                .frame(maxWidth: heroTitle * 10, alignment: .leading)
                .padding(.bottom, 40)
            Group {
                #if os(tvOS)
                HStack(spacing: 16) { welcomeButtons }
                #else
                // Side by side when both fit on one line each, else stacked: on an iPad in portrait the copy
                // column is about 430 pt and "Sign In to Cloud Drive" wrapped onto two lines.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { welcomeButtons }
                    VStack(alignment: .leading, spacing: 12) { welcomeButtons }
                }
                #endif
            }
            .appControlSize(.large)
            if store.importing {
                LoadingCard { .server(URL(string: store.subscriptionAddress)?.host(), title: L10n.text("Importing…")) }
                    .frame(maxWidth: heroTitle * 9)
                    .padding(.top, 24)
            }
        }
    }

    @ViewBuilder private var welcomeButtons: some View {
        // There is no default subscription. A cloud drive works without one (Cloud Files), and a
        // subscription address is added in Settings.
        RouteLink { CloudDriveView() } label: {
            Label(L10n.text("Sign In to Cloud Drive"), systemImage: "externaldrive.fill.badge.person.crop").lineLimit(1)
        }
        .controlButton(prominent: true).tint(Brand.accent)
        #if os(tvOS)
        .focused($primaryFocused)
        #endif
        Button { openSourceSettings(.subscription) } label: {
            Label(L10n.text("Add Subscription"), systemImage: "plus.circle.fill").lineLimit(1)
        }
        .controlButton().disabled(store.importing)
    }

    private var showsPosterWall: Bool {
        #if os(iOS)
        sizeClass != .compact
        #else
        true
        #endif
    }

    // MARK: Sections

    /// Every section switched off in Settings: say so, rather than leave a blank page.
    private var allHidden: some View {
        EmptyResults(symbol: AppSection.home.icon, title: AppSection.home.title, message: L10n.text("Choose what Watch Now shows in Settings."),
                     action: L10n.text("Settings"), actionSymbol: AppSection.settings.icon) { store.section = .settings }
            .padding(.top, 20)
    }

    private func pinnedSources(_ config: Subscription) -> some View {
        PinnedSourcesCards(pinned: store.orderedSites(config).filter { store.pinnedSources.contains($0, origin: config.origin) },
                           config: config, gutter: 0, spacing: Layout.headerSpacing) {
            SectionHeader(title: L10n.text("Pinned Sources")) { openSection(.sites) }
        }
    }

    private func continueWatching(_ entries: [PlaybackHistoryEntry], width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Layout.headerSpacing) {
            // SectionHeader only takes a title button, so the delete sits beside it (#3520):
            // clearing history lived only inside the history page, behind its "…" menu.
            HStack {
                SectionHeader(title: L10n.text("Continue Watching")) { openSection(.history) }
                Spacer()
                Button { confirmsClearHistory = true } label: {
                    Label(L10n.text("Clear history"), systemImage: "trash").labelStyle(.iconOnly)
                        #if !os(tvOS)
                        .frame(width: SourceStrip.controlSize, height: SourceStrip.controlSize)
                        .glassOrFill(.regular.interactive(), Color.primary.opacity(0.06), in: Circle())
                        .contentShape(Circle())
                        #endif
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.continueWatching.clearHistory")
            }
            #if os(iOS)
            if tablet, showsHomeHeroPoster, let entry = entries.first {
                tabletWatchShelf(entry: entry, paint: tabletPaint, remaining: Array(entries.dropFirst()), width: width)
            } else {
                compactWatchShelf(entries)
            }
            #else
            compactWatchShelf(entries)
            #endif
        }
        #if os(iOS)
        .sheet(item: $tabletChangingSource) { selected in
            DetailSourcesSheet(name: selected.context.videoName, year: selected.context.year, site: selected.context.sourceKey) { match in
                tabletChangingSource = nil
                store.switchHistorySource(selected, to: match)
            } searchAll: {
                tabletChangingSource = nil
                store.searchVideos(selected.context.videoName)
            }
        }
        #endif
    }

    private func compactWatchShelf(_ entries: [PlaybackHistoryEntry]) -> some View {
        ChipRow {
            HStack(spacing: Layout.cardSpacing) {
                ForEach(entries.prefix(12)) {
                    HistoryCard(entry: $0, posterAspectRatio: HistoryMetrics.landscapeShape, cardWidth: HistoryMetrics.landscapeCard)
                }
            }.padding(.vertical, 6)
        }
    }

    #if os(iOS)
    // One featured title and the remaining history share the section; no extra full-width hero or duplicate card.
    @ViewBuilder private func tabletWatchShelf(entry: PlaybackHistoryEntry, paint: DiscoverPaint?, remaining: [PlaybackHistoryEntry], width: CGFloat) -> some View {
        let available = max(240, min(width, Layout.maxWidth) - Layout.gutter * 2)
        if available >= 680, !remaining.isEmpty {
            let featuredWidth = min(available * 0.55, 640)
            let height = min(280, max(184, featuredWidth * 0.49))
            let rest = available - featuredWidth - Layout.cardSpacing
            let tileWidth = max(100, (rest - Layout.cardSpacing) / 2)
            HStack(alignment: .top, spacing: Layout.cardSpacing) {
                tabletFeaturedCard(entry, paint: paint, width: featuredWidth, height: height)
                LazyVGrid(columns: [GridItem(.fixed(tileWidth), spacing: Layout.cardSpacing), GridItem(.fixed(tileWidth))], spacing: 8) {
                    ForEach(remaining.prefix(4)) { recent in
                        tabletRecentCard(recent, width: tileWidth, height: (height - 8) / 2)
                    }
                }.frame(height: height, alignment: .top)
            }
            .accessibilityIdentifier("home.tablet.fusedHistory")
        } else {
            VStack(alignment: .leading, spacing: 10) {
                tabletFeaturedCard(entry, paint: paint, width: available, height: min(230, max(150, available * 0.43)))
                if !remaining.isEmpty { compactWatchShelf(remaining) }
            }
            .accessibilityIdentifier("home.tablet.fusedHistory")
        }
    }

    private func tabletFeaturedCard(_ entry: PlaybackHistoryEntry, paint: DiscoverPaint?, width: CGFloat, height: CGFloat) -> some View {
        TabletHistoryResumeLink(entry: entry) {
            ZStack(alignment: .bottomLeading) {
                Color.black
                if let paint {
                    Image(decorative: paint.image, scale: 1).resizable().scaledToFill()
                        .frame(width: width, height: height).clipped()
                } else {
                    // The large card's geometry never depends on the async painted image.
                    PosterImage(url: entry.context.poster, headers: entry.context.posterHeaders ?? [:], shape: HistoryMetrics.landscapeShape)
                        .frame(width: width, height: height).clipped()
                }
                LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.context.displayVideoName).font(.title2.weight(.bold)).lineLimit(2)
                    Text(HistoryFormat.status(entry)).font(.caption).lineLimit(1)
                    Label(L10n.text("Resume"), systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.white.opacity(0.22), in: Capsule())
                }
                .foregroundStyle(.white).padding(15)
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.tablet.featuredResume")
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .contextMenu { tabletHistorySourceMenu(entry) }
    }

    @ViewBuilder private func tabletHistorySourceMenu(_ entry: PlaybackHistoryEntry) -> some View {
        HistoryEntryMenu(entry: entry, onContinueWatching: true) { tabletChangingSource = entry }
    }

    private func tabletRecentCard(_ entry: PlaybackHistoryEntry, width: CGFloat, height: CGFloat) -> some View {
        TabletHistoryResumeLink(entry: entry) {
            ZStack(alignment: .bottomLeading) {
                Color.primary.opacity(0.08)
                PosterImage(url: entry.context.poster, headers: entry.context.posterHeaders ?? [:], shape: HistoryMetrics.landscapeShape)
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.context.displayVideoName).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(EpisodeLabels.historyLabel(entry.context.episodeName, showsDetails: false)).font(.caption2).lineLimit(1)
                }
                .foregroundStyle(.white).padding(8)
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.tablet.recentResume")
        .contextMenu { tabletHistorySourceMenu(entry) }
    }
    #endif

    private var favorites: some View {
        VStack(alignment: .leading, spacing: Layout.headerSpacing) {
            SectionHeader(title: store.homeFavoritesTitle) { openSection(.favorites) }
            ChipRow {
                HStack(spacing: Layout.cardSpacing) {
                    ForEach(Array(store.homeFavorites.prefix(12))) { item in
                        HomeFavoriteCard(item: item).frame(width: Layout.cardMin)
                    }
                }.padding(.vertical, 6)
            }
        }
    }

    private var mangaFavorites: some View {
        let items = MangaStore.shared.favorites
        return VStack(alignment: .leading, spacing: Layout.headerSpacing) {
            SectionHeader(title: HomeSection.mangaFavorites.title) { openSection(.manga) }
            ChipRow {
                HStack(spacing: Layout.cardSpacing) {
                    ForEach(Array(items.prefix(12))) { favorite in
                        MangaComicLink(comic: favorite.comic).frame(width: Layout.cardMin)
                    }
                }.padding(.vertical, 6)
            }
        }
        .accessibilityIdentifier("home.mangaFavorites")
    }

    private var novelFavorites: some View {
        let items = NovelLibrary.shown(NovelStore.shared.shelf)
        return VStack(alignment: .leading, spacing: Layout.headerSpacing) {
            SectionHeader(title: HomeSection.novelFavorites.title) { openSection(.novels) }
            ChipRow {
                HStack(spacing: Layout.cardSpacing) {
                    ForEach(Array(items.prefix(12))) { entry in
                        NovelBookLink(book: entry.book).frame(width: Layout.cardMin)
                    }
                }.padding(.vertical, 6)
            }
        }
        .accessibilityIdentifier("home.novelFavorites")
    }

    private func playlists(_ config: Subscription) -> some View {
        VStack(alignment: .leading, spacing: Layout.headerSpacing) {
            SectionHeader(title: L10n.text("Live TV")) { openSection(.live) }
            // Every platform, then one row of playlists. Grouped (#3089): a playlist-only subscription's card
            // shows the subscription's own name, as the Live tab does, instead of the playlist's generic one.
            LiveSourceGrid(sources: store.liveSources.filter(\.isBuiltIn) + store.liveSources.filter { !$0.isBuiltIn }.prefix(3), titled: false, grouped: true)
        }
    }

}

#if os(tvOS)
/// A favorite on Watch Now as one tile: quiet at rest, a white plate with dark text under focus. No heart: everything in
/// the row is a favorite.
private struct FavoriteTile<Content: View>: View {
    @Environment(\.isFocused) private var focused
    @ViewBuilder let content: Content
    var body: some View {
        content
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { TileSurface(focused: focused, radius: 16) }
        // Primary and secondary text turn dark on the white plate.
        .environment(\.colorScheme, focused ? .light : .dark)
    }
}
#endif

/// One of the 12 newest favorites on Watch Now, in the same panel as a channel card.
private struct HomeFavoriteCard: View {
    @Environment(Store.self) private var store
    @Environment(\.stripDrag) private var drag
    let item: FavoriteItem
    #if os(tvOS)
    private static let thumb: CGFloat = 72
    #else
    private static let thumb: CGFloat = 50
    #endif
    private static let posterWidth = thumb * 2 / 3

    var body: some View {
        #if os(tvOS)
        tvBody
        #else
        cardBody
        #endif
    }

    #if os(tvOS)
    /// One focusable tile per favorite, lit up on focus like the source cards. A heart button beside the card's own focus
    /// plate stuck out of it, and the remote could not press it: the tile's menu (press and hold) removes the favorite.
    @ViewBuilder private var tvBody: some View {
        switch item {
        case .live(let channel):
            tvButton(name: channel.name) { store.watchFavorite(channel) } label: {
                media(ChannelLogo(channel: channel), title: channel.name, subtitle: channel.displayGroup)
            }
        case .video(let video):
            let label = media(poster(url: video.poster, headers: video.posterHeaders), title: video.videoName, subtitle: video.sourceName)
            if let listing = video.listingVideo(), let client = store.catalogClient(for: video) {
                RouteLink { VideoDetailView(video: listing, client: client) } label: { FavoriteTile { label } }
                    .tileButton()
                    .contextMenu { FavoriteMenuButton(item: item, name: video.videoName) }
            } else {
                tvButton(name: video.videoName) { store.searchMissingFavoriteSource(video.videoName) } label: { label }
            }
        case .episode(let episode):
            tvButton(name: episode.video.videoName) { store.play(episode) } label: {
                media(poster(url: episode.video.poster, headers: episode.video.posterHeaders), title: episode.video.videoName, subtitle: episode.episodeName)
            }
        case .music(let saved):
            let track = store.favorites.liked(saved)
            tvButton(name: track.title) { store.music.play(track) } label: {
                media(MusicArtwork(url: track.artwork, size: Self.thumb), title: track.title, subtitle: track.artistLine)
            }
        case .cloud(let file):
            let cloud = file.cloudFile
            FavoriteCloudOpener(file: file) {
                FavoriteTile {
                    FileRowLabel(symbol: cloud.symbol, tint: cloud.tint, title: file.fileName,
                                 subtitle: CloudFiles.drive(key: file.driveKey)?.name ?? file.driveKey, chevron: cloud.isFolder)
                }
            }
            .tileButton()
            .contextMenu { FavoriteMenuButton(item: item, name: file.fileName) }
        }
    }

    private func tvButton<Label: View>(name: String, action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) { FavoriteTile { label() } }
            .tileButton()
            .contextMenu { FavoriteMenuButton(item: item, name: name) }
    }
    #endif

    @ViewBuilder private var cardBody: some View {
        switch item {
        case .live(let channel):
            ChannelCard(channel: channel) { store.watchFavorite($0) }
        case .video(let video):
            videoCard(video)
        case .episode(let episode):
            episodeCard(episode)
        case .music(let track):
            musicCard(track)
        case .cloud(let file):
            cloudCard(file)
        }
    }

    private func videoCard(_ video: FavoriteVideo) -> some View {
        HStack(spacing: 10) {
            FavoriteVideoOpener(video: video) {
                media(poster(url: video.poster, headers: video.posterHeaders), title: video.videoName, subtitle: video.sourceName)
            }
            FavoriteHeartButton(item: .video(video), name: video.videoName)
                .fixedSize()
                .allowsHitTesting(drag?.active != true)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .contentPanel()
    }

    private func episodeCard(_ episode: FavoriteEpisode) -> some View {
        HStack(spacing: 10) {
            Button {
                if drag?.active != true { store.play(episode) }
            } label: {
                media(poster(url: episode.video.poster, headers: episode.video.posterHeaders), title: episode.video.videoName, subtitle: episode.episodeName)
            }
            .cardButton()
            FavoriteHeartButton(item: .episode(episode), name: episode.video.videoName)
                .fixedSize()
                .allowsHitTesting(drag?.active != true)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .contentPanel()
    }

    private func musicCard(_ saved: MusicTrack) -> some View {
        // With the cover found since it was liked (#3865).
        let track = store.favorites.liked(saved)
        return HStack(spacing: 10) {
            Button {
                if drag?.active != true { store.music.play(track) }
            } label: {
                media(MusicArtwork(url: track.artwork, size: Self.thumb), title: track.title, subtitle: track.artistLine)
            }
            .cardButton()
            FavoriteHeartButton(item: .music(track), name: track.title)
                .fixedSize()
                .allowsHitTesting(drag?.active != true)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .contentPanel()
    }

    private func cloudCard(_ file: FavoriteCloudFile) -> some View {
        let cloud = file.cloudFile
        let driveName = CloudFiles.drive(key: file.driveKey)?.name ?? file.driveKey
        return HStack(spacing: 10) {
            FavoriteCloudOpener(file: file) {
                FileRowLabel(symbol: cloud.symbol, tint: cloud.tint, title: file.fileName, subtitle: driveName, chevron: cloud.isFolder)
            }
            .rowCardButton()
            FavoriteHeartButton(item: .cloud(file), name: file.fileName)
                .fixedSize()
                .allowsHitTesting(drag?.active != true)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .contentPanel()
    }

    private func poster(url: URL?, headers: [String: String]) -> some View {
        PosterImage(url: url, headers: headers)
            .frame(width: Self.posterWidth, height: Self.thumb)
            .posterClip(RoundedRectangle(cornerRadius: Self.thumb * 0.28, style: .continuous))
    }

    private func media<Art: View>(_ art: Art, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            art
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).foregroundStyle(.primary).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

/// The app icon artwork, masked like a home-screen icon: the one picked in Settings › App Icon.
struct AppMark: View {
    var size: CGFloat
    var body: some View {
        AppIcons.shared.artwork.resizable().interpolation(.high).scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .shadow(color: Color(red: 0.1, green: 0.55, blue: 1).opacity(0.35), radius: size * 0.22, y: size * 0.06)
    }
}

/// Poster tiles in staggered columns, fading into the canvas: this week's trending covers from Discover, each fading in
/// over its placeholder as it arrives. A tile with no cover (offline, or before the list answers) keeps its placeholder.
private struct PosterWall: View {
    /// The covers, kept for the session so coming back to the page draws them without asking again.
    @MainActor private static var loaded: [URL]?
    @State private var posters = PosterWall.loaded ?? []

    var body: some View {
        GeometryReader { proxy in
            let spacing = proxy.size.width * 0.045
            let width = (proxy.size.width - spacing * 2) / 3
            HStack(alignment: .top, spacing: spacing) {
                ForEach(0..<3, id: \.self) { column in
                    VStack(spacing: spacing) {
                        ForEach(0..<4, id: \.self) { row in
                            let index = column * 4 + row
                            PosterWallTile(index: index, width: width, poster: index < posters.count ? posters[index] : nil)
                        }
                    }
                    .offset(y: column == 1 ? -width * 0.55 : column == 2 ? -width * 0.15 : 0)
                }
            }
            .rotationEffect(.degrees(-6))
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
            .background { EllipticalGradient(colors: [Brand.cyan.opacity(0.3), .clear], endRadiusFraction: 0.5) }
            // An ellipse that reaches clear at the frame's edges, so no tile meets a hard clip.
            .mask { EllipticalGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.75), location: 0.45), .init(color: .clear, location: 1)], endRadiusFraction: 0.5) }
        }
        .task {
            guard Self.loaded == nil, let page = try? await TMDBCatalog.page(.trending), !Task.isCancelled else { return }
            let covers = Array(page.items.compactMap(\.poster).prefix(12))
            Self.loaded = covers
            posters = covers
        }
    }
}

/// One tile of the wall: the placeholder, and the cover fading in over it once loaded.
private struct PosterWallTile: View {
    private static let hues: [Color] = [Brand.cyan, Brand.indigo, Brand.teal, Brand.cyan.opacity(0.6)]
    private static let symbols = ["film", "sparkles.tv", "theatermasks", "music.note.tv", "popcorn", "star"]
    let index: Int
    let width: CGFloat
    let poster: URL?
    @State private var cover: CGImage?

    var body: some View {
        ZStack {
            placeholder
            if let cover {
                Image(decorative: cover, scale: 1).resizable().scaledToFill()
                    .frame(width: width, height: width * 1.5)
                    .transition(.opacity)
            }
        }
        .frame(width: width, height: width * 1.5)
        .clipShape(RoundedRectangle(cornerRadius: width * 0.08, style: .continuous))
        .task(id: poster) {
            guard let poster else { cover = nil; return }
            if let image = PosterPalette.cachedImage(poster) { cover = image; return }
            guard let image = await PosterPalette.image(poster), !Task.isCancelled else { return }
            // Down each column and across, rather than all at once.
            withAnimation(.easeOut(duration: 0.6).delay(Double(index / 4) * 0.12 + Double(index % 4) * 0.08)) { cover = image }
        }
    }

    private var placeholder: some View {
        let hue = Self.hues[index % Self.hues.count]
        let lit = index % 3 != 1
        return RoundedRectangle(cornerRadius: width * 0.08, style: .continuous)
            .fill(LinearGradient(colors: lit ? [hue.opacity(0.7), hue.opacity(0.28)] : [PosterSurface.raised, PosterSurface.base],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Image(systemName: Self.symbols[index % Self.symbols.count])
                    .font(.system(size: width * 0.26, weight: .semibold))
                    .foregroundStyle(.white.opacity(lit ? 0.55 : 0.18))
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: width * 0.04) {
                    Capsule().frame(width: width * 0.55, height: width * 0.05)
                    Capsule().frame(width: width * 0.32, height: width * 0.05)
                }
                .foregroundStyle(.white.opacity(lit ? 0.35 : 0.12))
                .padding(width * 0.09)
            }
    }
}

/// Neutral tile fills that track the canvas on every platform.
private enum PosterSurface {
    static let base = Color(light: Color(red: 0.88, green: 0.905, blue: 0.94), dark: Color(red: 0.065, green: 0.09, blue: 0.165))
    static let raised = Color(light: Color(red: 0.83, green: 0.86, blue: 0.91), dark: Color(red: 0.11, green: 0.15, blue: 0.25))
}

/// A section of Watch Now that Settings can hide. Each one shows until it is switched off, except the comics and novels
/// rows, which are off until switched on (`WatchNowLayout.offAtFirst`), in each profile on its own
/// (`WatchNowLayout.shows`).
enum HomeSection: String, CaseIterable, Identifiable {
    case upNext, continueWatching, pinnedSources, recommendations, favorites, mangaFavorites, novelFavorites, liveTV
    var id: String { rawValue }
    /// The sections Watch Now has.
    static var available: [HomeSection] { allCases.filter { $0 != .mangaFavorites && $0 != .novelFavorites } }
    /// The sections that are rows, in their default order: Up Next is the page's top, not a row.
    static var rowIDs: [String] { available.filter { $0 != .upNext }.map(\.rawValue) }
    var title: String {
        switch self {
        case .upNext: L10n.text("Up Next")
        case .continueWatching: L10n.text("Continue Watching")
        case .pinnedSources: L10n.text("Pinned Sources")
        case .recommendations: L10n.text("Recommendations")
        case .favorites: L10n.text("Favorites")
        case .mangaFavorites: L10n.text("Favorite Comics")
        case .novelFavorites: L10n.text("Favorite Novels")
        case .liveTV: L10n.text("Live TV")
        }
    }
    var symbol: String {
        switch self {
        case .upNext: "play.circle.fill"
        case .continueWatching: AppSection.history.icon
        case .pinnedSources: "pin.fill"
        case .recommendations: "sparkles"
        case .favorites: AppSection.favorites.icon
        case .mangaFavorites: AppSection.manga.icon
        case .novelFavorites: AppSection.novels.icon
        case .liveTV: AppSection.live.icon
        }
    }
    var tint: Color {
        switch self {
        case .upNext: Brand.cyan
        case .continueWatching: Brand.amber
        case .pinnedSources: .purple
        case .recommendations: .orange
        case .favorites: Brand.rose
        case .mangaFavorites: .teal
        case .novelFavorites: .indigo
        case .liveTV: .red
        }
    }
}

/// Settings → Watch Now: which sections the page shows, and whether history names a file's size and quality.
struct WatchNowSettingsView: View {
    @AppStorage(HistoryFileDetails.key) private var showsFileDetails = false
    var body: some View {
        SettingsPage(title: AppSection.home.title, symbol: AppSection.home.icon, glassCards: true) {
            // The rows in order, and the sources whose homes are rows of their own (#3808).
            WatchNowLayoutGroups()
            SettingsGroup(title: L10n.text("Playback History"),
                          footer: L10n.text("Playback History and Continue Watching show the file's size and picture quality beside the episode number, read from the file's name. A name without them shows the episode alone.")) {
                #if os(tvOS)
                TVSettingsToggle(title: L10n.text("Show File Size and Quality"), isOn: $showsFileDetails)
                #else
                Toggle(isOn: $showsFileDetails) {
                    FormLabel(symbol: "doc.text.fill", tint: .blue, title: L10n.text("Show File Size and Quality"))
                }
                .settingsSwitch()
                #endif
            }
            #if !os(tvOS)
            FollowAlertsSettingsGroup()
            #endif
        }
        .watchNowEditing()
    }
}

/// One section's switch, kept with the open profile's Watch Now layout.
struct HomeSectionToggle: View {
    @Environment(Store.self) private var store
    let section: HomeSection
    private var shown: Binding<Bool> {
        let layout = store.watchNowLayout, id = section.rawValue
        return Binding(get: { layout.shows(id) }, set: { layout.setShows(id, $0) })
    }
    var body: some View {
        Group {
            #if os(tvOS)
            TVSettingsToggle(title: section.title, isOn: shown)
            #else
            Toggle(isOn: shown) { FormLabel(symbol: section.symbol, tint: section.tint, title: section.title) }
                .settingsSwitch()
            #endif
        }
        .accessibilityIdentifier("settings.home." + section.rawValue)
    }
}
