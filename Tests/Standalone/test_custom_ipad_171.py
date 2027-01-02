"""Portable structural guards for the 1.8.71–1.8.73 iPad custom changes.
The actual Swift/SDK compile and device IPA verification stay in the workflow.
"""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

class CustomIPad171(unittest.TestCase):
    def read(self, path):
        return (ROOT / path).read_text(encoding="utf-8")

    def test_fused_history_and_independent_switches(self):
        home = self.read("App/HomeView.swift")
        self.assertIn("HomeHeroPosterPreference.key", home)
        self.assertIn("HeroTintPreference.key", home)
        self.assertIn("if tablet, !embeddedInWatch, usesPosterTint, let paint = tabletPaint", home)
        self.assertIn("if tablet, showsHomeHeroPoster, let entry", home)
        self.assertIn("remaining: Array(entries.dropFirst())", home)
        self.assertIn("remaining.prefix(4)", home)
        self.assertIn("compactWatchShelf(entries)", home)
        self.assertIn("home.tablet.fusedHistory", home)
        self.assertIn(".frame(width: 26, height: 3)", home)
        self.assertIn("home.continueWatching.clearHistory", home)

    def test_172_watch_canvas_and_quiet_refresh(self):
        home = self.read("App/HomeView.swift")
        unified = home.split("struct UnifiedWatchPage: View", 1)[1].split("struct HomeView: View", 1)[0]
        self.assertIn("tintPaint.color.ignoresSafeArea()", unified)
        self.assertNotIn("DiscoverBackdrop(", unified)
        self.assertIn("sharedTabletPaint: paint", unified)
        self.assertIn("Backdrop()", unified)
        self.assertNotIn(".background(.regularMaterial)", unified)
        search = self.read("App/DiscoveryView.swift")
        self.assertIn("if !groupedWatch, model.busy, let site", search)
        self.assertEqual(search.count("if !groupedWatch"), 3)
        self.assertIn("plainWatchStyle: groupedWatch", search)

    def test_173_unified_tint_source_routes_and_metadata_fallback(self):
        home = self.read("App/HomeView.swift").split("struct UnifiedWatchPage: View", 1)[1].split("struct HomeView: View", 1)[0]
        self.assertNotIn("store.watchPage == .home", home.split("private var featured", 1)[1].split("var body", 1)[0])
        prepare = self.read("App/HomeView.swift").split("struct WatchAppearancePreparation: ViewModifier", 1)[1].split("private struct UnifiedWatchScrollEdge", 1)[0]
        self.assertIn("DiscoverPainter.shared.tint(poster, headers:", prepare)
        self.assertIn("cacheOnly: true", prepare)
        live = self.read("App/LiveView.swift").split("struct LiveView: View", 1)[1].split("struct LiveSourcesEditor: View", 1)[0]
        self.assertIn("if !embeddedInWatch { Backdrop() }", live)
        self.assertIn("openSourceSettings(.live)", live)
        discover = self.read("App/DiscoverView.swift")
        self.assertNotIn("@StoredSetting(HeroTintPreference.key)", discover)
        root = self.read("App/RootView.swift")
        for step in ("path.append(AppSection.settings)", "path.append(AppSection.sites)", "path.append(route)", "SourcesLibraryView(page: .subscriptions, adds: true)", "LiveSourcesEditor(presented: false, adds: true)"):
            self.assertIn(step, root)
        self.assertIn("guard adds, !offeredAdd", self.read("App/SourcesLibraryView.swift"))
        douban = self.read("Sources/TVCore/DoubanRating.swift")
        self.assertIn("public static func cachedMatch(", douban)
        self.assertIn("Cache.write(match == nil ? missKey : key", douban)
        self.assertIn("if let cached = Cache.read(key) { return cached.score }", douban)
        self.assertIn("DoubanMetadataFallback(match: sourceDouban)", self.read("App/SitesView.swift"))
        self.assertIn("DoubanMetadataFallback(match: fallbackDouban)", self.read("App/DiscoverDetailView.swift"))

    def test_172_resume_and_episode_sort(self):
        detail = self.read("App/SitesView.swift")
        self.assertIn("if showsPadPage, !resumed { fullScreen = true }", detail)
        self.assertIn("old == resume.id, new == nil, watchChannel == nil", detail)
        self.assertIn("if items.count > 1 { episodeOrderButton }", detail)
        self.assertIn("watchLayout || showsPadPage", detail)
        root = self.read("App/RootView.swift")
        self.assertIn("NavigationPath([route])", root)
        self.assertIn("pendingWatchResume = route", root)
        history = self.read("App/PlaybackHistoryView.swift")
        self.assertIn("WatchPage.playsOnPad, details, let openWatchResume", history)

    def test_172_picker_drag_and_search_toolbar(self):
        picker = self.read("App/DownloadsView.swift")
        self.assertIn("PickerCheckmarkPan", picker)
        self.assertIn("touched.formIntersection(unlocked)", picker)
        self.assertIn("touched.subtract(drag.visited)", picker)
        self.assertIn("selection.formUnion(touched)", picker)
        self.assertIn("selection.subtract(touched)", picker)
        search = self.read("App/DiscoveryView.swift")
        actions = search.split("private func searchActions", 1)[1].split("private static var steadyActionsLast", 1)[0]
        self.assertLess(actions.index("searchSteadyActions(config)"), actions.index("refreshAll(config)"))
        self.assertIn("Button { editingSearchSources = true } label: { compactScopeLabel }", search)
        self.assertIn('searchRoundIcon("trash")', search)
        self.assertIn('searchRoundIcon("clock")', search)
        self.assertIn('searchRoundIcon("arrow.clockwise")', search)
        self.assertIn("SearchHeaderBar", search)
        self.assertIn("scrollEdgeEffectHidden(true, for: .top)", search)
        self.assertNotIn("Button { remove(query) }", self.read("App/SearchHistoryTags.swift"))

    def test_search_history_shared_component_callers(self):
        # SearchHistoryTags is shared by both Search and Discover's search sheet.
        # Validate every app call against the two-label initializer before allocating macOS.
        import re
        callers = set()
        for path in (ROOT / "App").rglob("*.swift"):
            source = path.read_text(encoding="utf-8")
            for match in re.finditer(r"\bSearchHistoryTags\s*\(", source):
                callers.add(path.relative_to(ROOT).as_posix())
                start = match.end()
                depth = 1
                end = start
                while end < len(source) and depth:
                    if source[end] == "(":
                        depth += 1
                    elif source[end] == ")":
                        depth -= 1
                    end += 1
                call = source[start:end - 1]
                self.assertEqual(depth, 0, f"Unbalanced SearchHistoryTags call in {path}")
                self.assertIn("queries:", call, str(path))
                self.assertIn("search:", call, str(path))
                self.assertNotRegex(call, r"\bremove\s*:", f"Obsolete SearchHistoryTags remove argument in {path}")
        self.assertTrue({"App/DiscoveryView.swift", "App/DiscoverSearchView.swift"} <= callers)
        self.assertNotIn("let remove:", self.read("App/SearchHistoryTags.swift"))

    def test_watch_header_and_scope(self):
        search = self.read("App/DiscoveryView.swift")
        header = search.split("private var watchRecommendationHeader", 1)[1].split("/// The source's picks", 1)[0]
        self.assertIn("WatchNavigationLabels.onDemandSources", header)
        self.assertIn("sourcePickerButton(site, includesDetails: false)", header)
        self.assertIn("watchRecommendationActions", header)
        self.assertIn('Image(systemName: "chevron.right")', header)
        self.assertIn("in: Circle()", header)
        self.assertIn("watchCategoryTab", search)
        self.assertIn("search.scope.compact", search)
        self.assertIn("search.sources.plainSidebar", search)
        self.assertIn("compactSourceSidebar ? 104 : 152", search)

    def test_full_refresh_ignores_temporary_restrictions(self):
        view = self.read("App/DiscoveryView.swift")
        model = self.read("Sources/TVCore/SearchModel.swift")
        self.assertIn("search.refreshAll", view)
        self.assertIn("model.limit(to: nil)", view)
        self.assertIn("forceRefresh: true", view)
        self.assertIn("if forceRefresh { scope = nil }", model)
        self.assertIn("paused = forceRefresh ? []", model)
        self.assertIn("if !forceRefresh, let store", model)
        self.assertIn("if !forceRefresh, let limits", model)
        self.assertIn("limits: forceRefresh ? .global", model)
        self.assertIn("retryFailures ? nil : .global", model)
        self.assertIn("#if !os(iOS)\n                if model.busy {\n                    SearchActivityList", view)
        self.assertIn("#if !os(iOS)\n        if !model.failures.isEmpty", view)

    def test_ranked_boards_respect_score_provenance(self):
        view = self.read("App/DiscoveryView.swift")
        self.assertIn("case featured, television, movies, variety", view)
        self.assertIn("DoubanCatalog.items(feed, count: 10", view)
        self.assertIn("fetchTMDB(kind.tmdb", view)
        self.assertIn("TMDBCatalog.page(feed, reload: reload)", view)
        self.assertIn("let score = douban ?? imdb ?? tmdb", view)
        self.assertIn('L10n.text("Not Yet Rated")', view)
        self.assertIn("board.items.enumerated()", view)
        self.assertIn("hotBoardInterval", view)
        self.assertIn("search.hotBoards.cache.v1", view)
        self.assertIn("if let board {", view)
        self.assertIn("boards.removeAll { $0.kind == kind }", view)
        self.assertIn("[3, 6, 12, 24]", view)

    def test_metadata_and_chart_regressions(self):
        view = self.read("App/DiscoveryView.swift")
        self.assertIn('Text(L10n.text("Recent Searches")).font(.title3.weight(.bold))', view)
        self.assertIn('Text(L10n.text("Film and TV Charts")).font(.title3.weight(.bold))', view)
        self.assertIn("SearchHotBoard.combined(from: boards)", view)
        self.assertIn("if let board = visibleHotBoards.first", view)
        self.assertIn("seen.insert(key); ids.insert(item.id); items.append(item)", view)
        self.assertIn("search.hotBoards.attempts.v1", view)
        self.assertIn("SearchHotBoard.load(kind, reload: force)", view)
        tmdb = self.read("Sources/TVCore/TMDBMatch.swift")
        self.assertIn("private actor TMDBReadGate", tmdb)
        self.assertIn("if let failure = cooldown.failure(for: url) { throw failure }", tmdb)
        self.assertIn("if let task = running[url]", tmdb)
        self.assertIn("retryAt: resetsAt ?? delay.map", tmdb)
        self.assertIn("AnswerCache.discoverKey", tmdb)
        self.assertIn("TMDBMatch.read(Page.self", self.read("Sources/TVCore/TMDBCatalog.swift"))
        self.assertIn("failure.status == 429 || failure.retryAt != nil", self.read("Sources/TVCore/TransientRetry.swift"))
        detail = self.read("App/DiscoverDetailView.swift")
        self.assertIn("await paintCover(nil, item)", detail)
        self.assertIn("value?.backdrop, item.backdrop", detail)
        self.assertIn("lookup.phase == .failed ? lookup.failureMessage", self.read("App/TMDBViews.swift"))
        self.assertIn("private static let lanes = 3", self.read("App/DiscoverView.swift"))
        self.assertIn("enrich: showsHomeHeroPoster", self.read("App/HomeView.swift"))
        self.assertIn("cacheOnly: true", self.read("App/WatchNowTV.swift"))

    def test_share_list_and_runtime_package(self):
        shares = self.read("App/CloudShareResultsView.swift")
        self.assertNotIn("更新时间未知", shares)
        self.assertNotIn("updated:", shares)
        self.assertIn("secondarySystemGroupedBackground", shares)
        nodes = self.read("Sources/TVCore/EmbeddedNodeHost.swift")
        self.assertIn("CatPaw runtime could not load. Check the app signature.", nodes)
        build = self.read("Scripts/build-custom-ipad.sh")
        self.assertIn("lipo -verify_arch arm64", build)
        self.assertIn("_node_start", build)

    def test_download_picker_dual_mode_and_complete_names(self):
        body = self.read("App/DownloadsView.swift").split("struct DownloadPicker: View", 1)[1].split("private struct EpisodeRangePrompt", 1)[0]
        self.assertIn("pickerUsesFileNames = false", body)
        self.assertIn("presentationSizing(.page)", body)
        self.assertIn("selection: $pickerDetent", body)
        self.assertIn("EpisodeLabels.labels(items)", body)
        self.assertIn("EpisodeLabels.downloadSelectionTitle(episode.name", body)
        self.assertIn("GridItem(.adaptive(minimum: 130)", body)
        self.assertIn("pickerUsesFileNames || knownEpisodes.isEmpty", body)
        self.assertIn("counts[$0] == 1", body)
        self.assertIn("EpisodeFileInfo.estimatedBytes(episode.name)", body)
        name = body.split("private func pickerFileRow", 1)[1].split("private func pickerToggle", 1)[0]
        self.assertIn("Text(episode.name)", name)
        self.assertIn("fixedSize(horizontal: false, vertical: true)", name)
        self.assertNotIn("lineLimit(", name)
        self.assertNotIn("truncationMode", name)
        self.assertIn("selection.formUnion(picked.filter(offered.contains))", body)
        self.assertIn("library.download(source(episode)", body)
        self.assertIn(".disabled(locked)", body)

    def test_only_60fps_badge_in_playback_episode_cards(self):
        tags = self.read("Sources/TVCore/MediaTags.swift")
        detail = self.read("Sources/TVCore/EpisodeFileInfo.swift")
        badge = self.read("App/MediaBadgeViews.swift")
        cover = self.read("App/TMDBViews.swift")
        self.assertIn('$0.kind != .frameRate || $0.text == "60FPS"', tags)
        self.assertIn("[.resolution, .codec, .frameRate]", tags)
        self.assertIn('if badge.kind == .frameRate { return badge.text == "60FPS" }', detail)
        self.assertIn("MediaBadge.episodeCoverOrder", badge)
        self.assertIn("line([fps])", badge)
        self.assertEqual(cover.count("EpisodeCoverBadges(badges: badges)"), 2)

    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler unavailable")
    def test_cache_picker_and_fps_swift_smoke(self):
        # The production source, not a Python reimplementation. These two lightweight types stand in for
        # the rest of TVCore solely so the portable logic can run before a Mac is allocated.
        support = """
import Foundation
public struct Episode: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let flag: String
}
public enum L10n {
    public static func text(_ key: String, _ args: CVarArg..., language: String? = nil) -> String {
        args.isEmpty ? key : String(format: key, arguments: args)
    }
}
"""
        checks = """
import Foundation
let filename = "[2.9GB]Show.S01E01.2160p.HDR10.Atmos.60fps.H.265.mkv"
let detail = EpisodeFileInfo.detail(filename, besides: "Episode 1", badges: true)
precondition(Array(MediaBadge.episodeCoverOrder(detail?.badges ?? []).prefix(3)).map(\\.text) == ["4K", "H.265", "60FPS"])
for suffix in ["60fps", "60 FPS", "60帧", "60.0fps", "2160p60"] {
    precondition(EpisodeFileInfo.detail("Show.E01.\\(suffix).mkv", badges: true)?.badges.contains(where: { $0.text == "60FPS" }) == true, suffix)
}
for suffix in ["23.976fps", "24fps", "25fps", "29.97fps", "50fps", "59.94fps", "120fps", "60M", "2160p60.5"] {
    let badges = EpisodeFileInfo.detail("Show.E01.\\(suffix).H.265.mkv", badges: true)?.badges ?? []
    precondition(!badges.contains(where: { $0.kind == .frameRate }), suffix)
}
precondition(EpisodeFileInfo.estimatedBytes(filename) == 2_900_000_000)
precondition(EpisodeFileInfo.estimatedBytes("[1.5GiB]Show.S01E02.mkv") == 1_610_612_736)
precondition(EpisodeFileInfo.estimatedBytes("第10集 60M") == nil)
precondition(EpisodeLabels.downloadSelectionTitle(filename, language: "en") == "S1 Episode 1")
precondition(EpisodeLabels.downloadSelectionTitle("A long unnumbered filename.mkv") == nil)
"""
        sources = ["Sources/TVCore/MediaTags.swift", "Sources/TVCore/EpisodeLabels.swift", "Sources/TVCore/EpisodeFileInfo.swift"]
        with tempfile.TemporaryDirectory() as folder:
            folder = pathlib.Path(folder)
            (folder / "Support.swift").write_text(support, encoding="utf-8")
            (folder / "main.swift").write_text(checks, encoding="utf-8")
            output = folder / "checks"
            subprocess.run(["swiftc", "-swift-version", "6", *sources, str(folder / "Support.swift"), str(folder / "main.swift"), "-o", str(output)], cwd=ROOT, check=True)
            subprocess.run([str(output)], cwd=ROOT, check=True)
        subprocess.run(["swiftc", "-frontend", "-parse", "-swift-version", "6", "App/DownloadsView.swift", "App/MediaBadgeViews.swift", "App/TMDBViews.swift", *sources], cwd=ROOT, check=True)

    def test_stability_search_and_history_contracts(self):
        limits = self.read("Sources/TVCore/DiscoverSearchLimits.swift")
        model = self.read("Sources/TVCore/SearchModel.swift")
        self.assertIn("SearchLimits(sources: Int.max, perSource: .seconds(60))", limits)
        self.assertIn("site.preferredRuntime == .jar && !javaReady ? nil : perSource", limits)
        self.assertIn("limits: forceRefresh ? .global : (self.limits ?? (retryFailures ? nil : .global))", model)
        store = self.read("App/Store.swift")
        self.assertIn("func switchHistorySource", store)
        self.assertIn("resumingHistoryID == entry.id, playing == original", store)
        self.assertIn('AgentToolKit.withTimeout(30, "Changing source")', store)
        self.assertIn('SourceSwitch.episode(named: entry.context.episodeName', store)
        self.assertIn('tabletHistorySourceMenu(entry)', self.read("App/HomeView.swift"))
        history = self.read("Sources/TVCore/PlaybackHistory.swift")
        self.assertIn("decodeIfPresent(Int.self, forKey: .episodeTotal)", history)

    def test_stability_metadata_and_config_protection(self):
        picker = self.read("App/TMDBViews.swift")
        self.assertIn("case .notFound, .failed:", picker)
        self.assertIn("func clearLinkResult()", picker)
        self.assertIn("await lookup.choose(found.mediaType, id: found.id, season: foundSeason)", picker)
        source = self.read("Sources/TVCore/SecretStore.swift")
        self.assertIn('account + ".damaged"', source)
        self.assertIn("try store.set(data, name)", source)
        for path in ("SourceVariables.swift", "SourceCookies.swift"):
            source = self.read("Sources/TVCore/" + path)
            self.assertIn("try vault.decodePreservingDamage(", source)
            self.assertIn("_ = try load()", source)
        subtitles = self.read("Sources/TVCore/SubtitleSources.swift")
        self.assertIn("try manager.moveItem(at: file, to: copy)", subtitles)
        self.assertIn("guard canSave else { return }", subtitles)

    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler unavailable")
    def test_stability_changed_swift_parses(self):
        paths = [
            "App/HomeView.swift", "App/PlaybackHistoryView.swift", "App/SitesView.swift",
            "App/RootView.swift", "App/LiveView.swift", "App/SettingsView.swift", "App/SourcesLibraryView.swift",
            "App/DiscoverArtwork.swift", "Sources/TVCore/DoubanRating.swift", "Tests/TVCoreTests/DoubanRatingTests.swift",
            "App/Store.swift", "App/TMDBViews.swift", "App/WatchNowPhone.swift",
            "App/DiscoveryView.swift", "App/DiscoverView.swift", "App/DiscoverDetailView.swift", "App/WatchNowTV.swift",
            "Sources/TVCore/TMDBCatalog.swift", "Sources/TVCore/TransientRetry.swift", "Tests/TVCoreTests/TransientRetryTests.swift",
            "Sources/TVCore/DiscoverSearchLimits.swift", "Sources/TVCore/PlaybackHistory.swift",
            "Sources/TVCore/SearchModel.swift", "Sources/TVCore/SecretStore.swift",
            "Sources/TVCore/SourceCookies.swift", "Sources/TVCore/SourceTitleMatch.swift",
            "Sources/TVCore/SourceVariables.swift", "Sources/TVCore/SubtitleSources.swift",
            "Sources/TVCore/TMDBMatch.swift", "Tests/TVCoreTests/DiscoverSearchLimitsTests.swift",
            "Tests/TVCoreTests/PlaybackHistoryTests.swift", "Tests/TVCoreTests/SourceSwitchTests.swift",
            "Tests/TVCoreTests/SourceVariablesTests.swift", "Tests/TVCoreTests/SubtitleSourceLibraryTests.swift",
            "Tests/TVCoreTests/TMDBMatchTests.swift",
        ]
        for path in paths:
            subprocess.run(["swiftc", "-frontend", "-parse", "-swift-version", "6", path], cwd=ROOT, check=True)

    def test_version_and_preflight(self):
        flow = self.read(".github/workflows/custom-ipad.yml")
        build = self.read("Scripts/build-custom-ipad.sh")
        self.assertIn("CUSTOM_MARKETING_VERSION: '1.8.77'", flow)
        self.assertIn("CUSTOM_BUILD_NUMBER: '116'", flow)
        self.assertIn('MARKETING_VERSION=$CUSTOM_MARKETING_VERSION', build)
        self.assertIn('CURRENT_PROJECT_VERSION=$CUSTOM_BUILD_NUMBER', build)
        self.assertIn("Print :CFBundleShortVersionString", build)
        self.assertIn("Print :CFBundleVersion", build)
        self.assertIn("test_custom_ipad_171.py", flow)
        self.assertIn("needs: preflight", flow)
        self.assertIn("1.8.77 (116)", flow)
        self.assertIn("review/ipad-1.8.70", flow)

if __name__ == "__main__":
    unittest.main()
