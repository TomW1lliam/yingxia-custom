"""Portable structural guards for the 1.8.71 iPad custom changes.
The actual Swift/SDK compile and device IPA verification stay in the workflow.
"""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

class CustomIPad171(unittest.TestCase):
    def read(self, path):
        return (ROOT / path).read_text(encoding="utf-8")

    def test_fused_history_and_independent_switches(self):
        home = self.read("App/HomeView.swift")
        self.assertIn("HomeHeroPosterPreference.key", home)
        self.assertIn("HeroTintPreference.key", home)
        self.assertIn("if tablet, usesPosterTint, let paint = tabletPaint", home)
        self.assertIn("if tablet, showsHomeHeroPoster, let entry", home)
        self.assertIn("remaining: Array(entries.dropFirst())", home)
        self.assertIn("remaining.prefix(4)", home)
        self.assertIn("compactWatchShelf(entries)", home)
        self.assertIn("home.tablet.fusedHistory", home)
        self.assertIn(".frame(width: 26, height: 3)", home)
        self.assertIn("home.continueWatching.clearHistory", home)

    def test_watch_header_and_scope(self):
        search = self.read("App/DiscoveryView.swift")
        header = search.split("private var watchRecommendationHeader", 1)[1].split("/// The source's picks", 1)[0]
        self.assertIn('L10n.text("Video Sources")', header)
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
        self.assertIn("limits: forceRefresh ? nil", model)
        self.assertIn("#if !os(iOS)\n                if model.busy {\n                    SearchActivityList", view)
        self.assertIn("#if !os(iOS)\n        if !model.failures.isEmpty", view)

    def test_ranked_boards_respect_score_provenance(self):
        view = self.read("App/DiscoveryView.swift")
        self.assertIn("case featured, television, movies, variety", view)
        self.assertIn("DoubanCatalog.items(feed, count: 10", view)
        self.assertIn("TMDBCatalog.page(kind.tmdb", view)
        self.assertIn("let score = douban ?? imdb ?? tmdb", view)
        self.assertIn('L10n.text("Not Yet Rated")', view)
        self.assertIn("board.items.enumerated()", view)
        self.assertIn("hotBoardInterval", view)
        self.assertIn("search.hotBoards.cache.v1", view)
        self.assertIn("before.filter { old in !updated.contains", view)
        self.assertIn("[3, 6, 12, 24]", view)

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

    def test_download_picker_single_column_and_complete_names(self):
        body = self.read("App/DownloadsView.swift").split("struct DownloadPicker: View", 1)[1].split("private struct EpisodeRangePrompt", 1)[0]
        self.assertIn("#if os(iOS) || os(tvOS)\n        [GridItem(.flexible())]", body)
        self.assertIn("pickerDetent: PresentationDetent = .large", body)
        self.assertIn("selection: $pickerDetent", body)
        self.assertIn("EpisodeLabels.labels(items)", body)
        self.assertIn("EpisodeLabels.pickerTitle(episode.name", body)
        self.assertIn("EpisodeFileInfo.summary(episode.name, besides: title)", body)
        name = body.split("private func pickerName", 1)[1].split("private func row", 1)[0]
        self.assertIn("Text(episode.name)", name)
        self.assertIn("fixedSize(horizontal: false, vertical: true)", name)
        self.assertNotIn("lineLimit(", name)
        self.assertNotIn("truncationMode", name)
        # The original selection, range selection, cached locks and IDs remain unchanged.
        self.assertIn("selection.formUnion(picked.filter(offered.contains))", body)
        self.assertIn("library.download(source(episode)", body)
        self.assertIn(".disabled(locked)", body)

    def test_version_and_preflight(self):
        project = self.read("project.yml")
        flow = self.read(".github/workflows/custom-ipad.yml")
        self.assertIn("MARKETING_VERSION: '1.8.71'", project)
        self.assertIn("CURRENT_PROJECT_VERSION: '110'", project)
        self.assertIn("test_custom_ipad_171.py", flow)
        self.assertIn("needs: preflight", flow)
        self.assertIn("1.8.71 (110)", flow)
        self.assertIn("review/ipad-1.8.70", flow)

if __name__ == "__main__":
    unittest.main()
