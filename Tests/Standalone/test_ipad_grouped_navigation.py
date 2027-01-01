"""Regression checks for the unified iPad navigation and the in-place source dropdown."""
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class GroupedNavigationTests(unittest.TestCase):
    def test_root_and_more_use_one_arrangement(self):
        root = (ROOT / "App/RootView.swift").read_text()
        more = (ROOT / "App/MoreView.swift").read_text()
        self.assertIn("return phoneArrangement.bar + [.more]", root)
        self.assertIn("PhoneTabs.groupedIPad(moreOrder: storedIPadMoreOrder", root)
        self.assertIn(".environment(\\.sectionsInMore, inMore)", root)
        self.assertIn("let sections = sectionsInMore", more)
        self.assertNotIn("phoneTabs ? inMore : []", root)
        self.assertNotIn("if !phone && store.section == .more", root)
        self.assertIn("let topBar = tabs", root)
        self.assertIn('.customizationID(PhoneTabs.usesGroupedIPad ? "custom-ipad-grouped-v1."', root)
        self.assertIn(".customizationBehavior(.disabled, for: .tabBar)", root)
        self.assertNotIn(".tabViewCustomization(topBarCustomization)", root)

    def test_more_editor_preserves_group_membership(self):
        more = (ROOT / "App/MoreView.swift").read_text()
        editor = more[more.index("private struct GroupedIPadTabEditor"):more.index("/// Two draggable sections")]
        self.assertIn("ForEach(visiblePrimary + [.more])", editor)
        self.assertIn("ForEach(order)", editor)
        self.assertEqual(editor.count(".onMove"), 1)
        self.assertIn("savedOrder = order.map", editor)
        self.assertIn("item == .settings || !hidden.contains(item)", more)

    def test_dropdown_switches_in_place_using_real_sources(self):
        source = (ROOT / "App/DiscoveryView.swift").read_text()
        view = source[source.index("struct RecommendationsView: View"):]
        self.assertIn("recommendationSourceDropdown(current: site)", view)
        self.assertIn(".popover(isPresented: $choosingSource, arrowEdge: .top)", view)
        self.assertIn("let candidates = sites.filter", view)
        self.assertIn("ForEach(candidates)", view)
        self.assertIn("candidate.key == current.key", view)
        self.assertIn("if current.key != candidate.key { choose(candidate) }", view)
        self.assertIn("sourceKey = candidate.key", view)
        self.assertIn("categoryFilters = [:]", view)
        self.assertIn("store.recommendationSites(config)", view)

    def test_unified_watch_routes_and_content(self):
        root = (ROOT / "App/RootView.swift").read_text()
        home = (ROOT / "App/HomeView.swift").read_text()
        live = (ROOT / "App/LiveView.swift").read_text()
        store = (ROOT / "App/Store.swift").read_text()
        search = (ROOT / "App/DiscoveryView.swift").read_text()
        self.assertIn('home = "Watch Now"', root)
        self.assertIn('search = "Global Search"', root)
        self.assertIn('if self == .search { return L10n.text("Search") }', root)
        self.assertIn('section == .live { return .home }', root)
        self.assertIn('store.section = store.watchPage', root)
        self.assertIn('if section == .home || section == .live { watchPage = section }', store)
        self.assertIn('UnifiedWatchPage()', root)
        self.assertIn('kind(.home, title: WatchNavigationLabels.onDemand)', home)
        self.assertIn('kind(.live, title: L10n.text("Live TV"))', home)
        self.assertIn('LiveView(embeddedInWatch: true)', home)
        self.assertIn('HomeView(embeddedInWatch: true, sharedTabletPaint: paint)', home)
        self.assertIn('!(embeddedInWatch && $0 == .liveTV)', home)
        self.assertIn('inlineLiveControls', live)
        self.assertIn('watchRecommendationHeader', search)
        self.assertIn('.screenTitle(L10n.text("Search"))', search)

    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler available in CI")
    def test_grouping_function_with_swift(self):
        more = (ROOT / "App/MoreView.swift").read_text()
        start = more.index("    static func groupedIPad(")
        end = more.index("    /// Off: the bar", start)
        function = more[start:end]
        standard = re.search(r"    static let standard = PhoneTabs\(bar: .*\)", more).group(0)
        code = """
enum AppSection: String, Equatable {
    case home, discover, live, search, sites, files, history, favorites, downloads, incognito, settings, music, manga, more
}
struct PhoneTabs {
    var bar: [AppSection]
    var more: [AppSection]
""" + standard + "\n" + function + """
}
let normal = PhoneTabs.groupedIPad(moreOrder: "")
precondition(normal.bar == [.home, .discover, .search])
precondition(!normal.more.contains(.live))
precondition(PhoneTabs.groupedIPad(moreOrder: "", hiding: [.home]).bar == [.home, .discover, .search])
precondition(PhoneTabs.groupedIPad(moreOrder: "", hiding: [.home, .live]).bar == [.discover, .search])
precondition(normal.more == [.sites, .files, .history, .favorites, .downloads, .incognito, .settings])
let migrated = PhoneTabs.groupedIPad(moreOrder: "settings,settings,home,manga,sites,music,more,downloads", hiding: [.settings, .files, .live])
precondition(migrated.bar == [.home, .discover, .search])
precondition(migrated.more == [.settings, .sites, .downloads, .history, .favorites, .incognito])
precondition(!migrated.more.contains(.home) && !migrated.more.contains(.music))
print("iPad grouped navigation assertions passed")
"""
        with tempfile.TemporaryDirectory() as temp:
            file = pathlib.Path(temp) / "main.swift"
            binary = pathlib.Path(temp) / "test"
            file.write_text(code)
            subprocess.run(["swiftc", str(file), "-o", str(binary)], check=True)
            subprocess.run([str(binary)], check=True)


if __name__ == "__main__":
    unittest.main()
