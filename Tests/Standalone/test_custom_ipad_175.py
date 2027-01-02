"""Regression guards for grouped Watch appearance, source ordering and primary navigation."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

def read(name):
    return (ROOT / name).read_text(encoding="utf-8")

class CustomIPad175(unittest.TestCase):
    def test_watch_appearance_survives_primary_switch_and_keeps_layout(self):
        root = read("App/RootView.swift")
        home = read("App/HomeView.swift")
        page = home.split("struct UnifiedWatchPage: View", 1)[1].split("struct HomeView: View", 1)[0]
        prep = home.split("struct WatchAppearancePreparation: ViewModifier", 1)[1].split("private struct UnifiedWatchScrollEdge", 1)[0]
        self.assertIn("@State private var watchAppearance = UnifiedWatchAppearance()", root)
        self.assertIn(".modifier(WatchAppearancePreparation(appearance: watchAppearance))", root)
        self.assertIn(".environment(\\.unifiedWatchAppearance, appearance)", prep)
        self.assertNotIn("store.section", prep)
        self.assertNotIn(".task(", page)
        self.assertIn("appearance.hero?.key != key", prep)
        self.assertIn("appearance.vodTint?.key != key", prep)
        self.assertIn("appearance.liveTint?.key != liveKey", prep)
        self.assertIn("!Task.isCancelled", prep)
        self.assertIn("if tablet, showsHomeHeroPoster, let entry = entries.first {", home)
        self.assertIn("tabletWatchShelf(entry: entry, paint: tabletPaint", home)
        self.assertIn("paint: DiscoverPaint?, width:", home)
        self.assertIn("!embeddedInWatch, !settled, showsPlaceholder(config)", home)
        self.assertIn("PosterImage(url: entry.context.poster", home)

    def test_independent_live_tint_and_native_glass(self):
        home = read("App/HomeView.swift")
        page = home.split("struct UnifiedWatchPage: View", 1)[1].split("struct HomeView: View", 1)[0]
        self.assertIn("store.recentLive.first?.channel", home)
        self.assertIn("poster: channel?.logo, headers: [:]", home)
        self.assertIn("DiscoverPainter.shared.tint(logo)", home)
        self.assertIn("appearance?.liveTint", page)
        self.assertIn("appearance?.vodTint", page)
        self.assertIn("UnifiedWatchAppearance.fallback", page)
        self.assertIn("pages.padding(.top, proxy.safeAreaInsets.top)", page)
        self.assertIn(".ignoresSafeArea(edges: .top)", page)
        self.assertIn(".toolbarBackground(.hidden, for: .navigationBar)", page)
        self.assertIn(".toolbarBackground(.hidden, for: .tabBar)", home)
        self.assertNotIn("@StoredSetting(HeroTintPreference.key)", read("App/DiscoverView.swift"))

    def test_source_order_matches_watch_and_keeps_search_only(self):
        search = read("App/DiscoveryView.swift")
        root = read("App/RootView.swift")
        self.assertIn("case \"zh-Hans\": \"点播源\"", root)
        self.assertEqual(search.count("Text(WatchNavigationLabels.onDemandSources)"), 2)
        self.assertIn("config.map { store.recommendationSites($0).map(\\.id) }", search)
        self.assertIn("watchOrder: watchOrder", search)
        self.assertIn("WatchSourceSidebarOrder.arrange(baseOrder", search)
        self.assertIn("watchOrder != nil || store.sourceOrder.enabled ? items", search)

    def test_primary_swipe_does_not_steal_detail_or_horizontal_scroll(self):
        root = read("App/RootView.swift")
        for required in ("sectionPaths.path(for: selected).path.isEmpty", "!messageWaits",
                         "tabSelection.wrappedValue = tabs[next]", "current is UIControl",
                         "current is UITextField", "Self.horizontal(scroll)", "presentedViewController == nil",
                         "startedOn == currentTab()", "pan.view?.removeGestureRecognizer(pan)",
                         "gesture.maximumNumberOfTouches = 1",
                         "override func gestureRecognizerShouldBegin(",
                         "guard gestureRecognizer === pan else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }"):
            self.assertIn(required, root)
        self.assertIn(".tabViewStyle(.sidebarAdaptable)", root)

    def test_primary_swipe_follows_drag_and_settles(self):
        root = read("App/RootView.swift")
        handler = root.split("@objc private func panned", 1)[1].split("\n    }", 1)[0]
        self.assertIn("recognizer.state == .changed", handler)
        self.assertIn("changed(delta.x, bounds.width)", handler)
        self.assertIn("step(direction, bounds.width)", handler)
        self.assertIn("} else { cancelled() }", handler)
        self.assertIn("IPadPrimarySwipeOrder.dragOffset(x", root)
        self.assertIn("IPadPrimarySwipeOrder.arrivalOffset(direction: delta", root)
        self.assertIn("primarySwipePage = tabs[next]", root)
        self.assertIn("primarySwipeOffset = arrival", root)
        self.assertIn("tabPage(item).offset(x: primarySwipePage == item ? primarySwipeOffset : 0)", root)
        self.assertIn("withAnimation(.easeOut(duration: 0.25)) { primarySwipeOffset = 0 }", root)
        self.assertIn("guard primarySwipeToken == token else { return }", root)
        self.assertIn("if let page = primarySwipePage, page != selected { resetPrimarySwipe() }", root)
        self.assertIn("if phase != .active { resetPrimarySwipe() }", root)
        self.assertIn("store.playing == nil, !primarySwipeSettling", root)
        self.assertIn("if reducesPrimaryMotion", root)

    def test_immersive_ink_uses_contrast_not_default_grey(self):
        home = read("App/HomeView.swift")
        self.assertIn("WatchInkContrast(red:", home)
        self.assertIn(".foregroundStyle(primaryInk, secondaryInk,", home)
        self.assertIn(".tint(accentInk)", home)
        self.assertIn(".barsColorScheme(inkScheme)", home)
        self.assertIn("ratio >= 4.5", home)

    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler unavailable")
    def test_executable_order_swipe_and_ink_rules(self):
        def extract(path, declaration):
            return declaration + read(path).split(declaration, 1)[1].split("\n}", 1)[0] + "\n}"
        code = "import Foundation\n" + "\n".join([
            extract("App/DiscoveryView.swift", "enum WatchSourceSidebarOrder {"),
            extract("App/RootView.swift", "enum IPadPrimarySwipeOrder {"),
            extract("App/HomeView.swift", "struct WatchInkContrast {"),
        ]) + """
let sites = ["search-only-1", "b", "a", "search-only-2", "c"]
precondition(WatchSourceSidebarOrder.arrange(sites, by: ["a","b","a","c"], id: { $0 }) == ["a","b","c","search-only-1","search-only-2"])
precondition(WatchSourceSidebarOrder.arrange(sites, by: [], id: { $0 }) == sites)
precondition(WatchSourceSidebarOrder.arrange(["b","a","b"], by: ["a","b"], id: { $0 }) == ["a","b","b"])
precondition(IPadPrimarySwipeOrder.nextIndex(0, count: 4, delta: -1) == nil)
precondition(IPadPrimarySwipeOrder.nextIndex(3, count: 4, delta: 1) == nil)
precondition(IPadPrimarySwipeOrder.nextIndex(1, count: 4, delta: -1) == 0)
precondition(IPadPrimarySwipeOrder.nextIndex(1, count: 4, delta: 1) == 2)
precondition(IPadPrimarySwipeOrder.nextIndex(0, count: 0, delta: 1) == nil)
precondition(IPadPrimarySwipeOrder.step(x: -95, y: 10) == 1)
precondition(IPadPrimarySwipeOrder.step(x: 95, y: 10) == -1)
precondition(IPadPrimarySwipeOrder.step(x: 95, y: 85) == nil)
precondition(IPadPrimarySwipeOrder.step(x: 40, y: 0) == nil)
precondition(IPadPrimarySwipeOrder.dragOffset(-160, width: 800, hasNeighbour: true) == -160)
precondition(IPadPrimarySwipeOrder.dragOffset(160, width: 800, hasNeighbour: true) == 160)
precondition(IPadPrimarySwipeOrder.dragOffset(-1000, width: 800, hasNeighbour: true) == -800)
precondition(abs(IPadPrimarySwipeOrder.dragOffset(160, width: 800, hasNeighbour: false) - 38.4) < 0.001)
precondition(IPadPrimarySwipeOrder.dragOffset(1000, width: 800, hasNeighbour: false) == 96)
precondition(IPadPrimarySwipeOrder.arrivalOffset(direction: 1, width: 800, dragged: -160) == 640)
precondition(IPadPrimarySwipeOrder.arrivalOffset(direction: -1, width: 800, dragged: 160) == -640)
precondition(IPadPrimarySwipeOrder.arrivalOffset(direction: 1, width: 800, dragged: 160) == 800)
precondition(IPadPrimarySwipeOrder.dragOffset(10, width: 0, hasNeighbour: true) == 0)
precondition(IPadPrimarySwipeOrder.arrivalOffset(direction: 0, width: 800, dragged: -100) == 0)
for r in stride(from: 0.0, through: 1.0, by: 0.1) {
    for g in stride(from: 0.0, through: 1.0, by: 0.1) {
        for b in stride(from: 0.0, through: 1.0, by: 0.1) {
            let rule = WatchInkContrast(red: r, green: g, blue: b)
            let ink = rule.light ? 1.0 : 0.0
            let bg = WatchInkContrast.luminance(r, g, b)
            for alpha in [1.0, rule.secondaryOpacity, rule.tertiaryOpacity] {
                let fg = WatchInkContrast.luminance(r * (1-alpha) + ink*alpha, g * (1-alpha) + ink*alpha, b * (1-alpha) + ink*alpha)
                precondition((max(bg, fg)+0.05)/(min(bg,fg)+0.05) >= 4.5)
            }
        }
    }
}
"""
        with tempfile.TemporaryDirectory() as directory:
            p = pathlib.Path(directory)
            (p / "main.swift").write_text(code, encoding="utf-8")
            subprocess.run(["swiftc", "-swift-version", "6", str(p/"main.swift"), "-o", str(p/"test")], check=True)
            subprocess.run([str(p/"test")], check=True)

if __name__ == "__main__":
    unittest.main()
