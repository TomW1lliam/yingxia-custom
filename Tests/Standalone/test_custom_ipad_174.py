"""Local structural and Swift executable guards for the 1.8.74 fixes."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

def read(name):
    return (ROOT / name).read_text(encoding="utf-8")

class Hotfix174(unittest.TestCase):
    def test_discover_keeps_previous_answers_and_real_fallback(self):
        discover = read("App/DiscoverView.swift")
        self.assertIn("guard !page.items.isEmpty", discover)
        self.assertIn("guard !next.isEmpty else { return }", discover)
        self.assertIn("DiscoverBackdrop(paint: doubanHeroPaint", discover)
        self.assertIn("RouteLink { DoubanTitleView(item: item) }", discover)
        self.assertIn("model.douban.values.allSatisfy", discover)
        self.assertNotIn("@StoredSetting(HeroTintPreference.key)", discover)

    def test_poster_has_common_actions_and_clear_alert(self):
        home = read("App/HomeView.swift")
        self.assertIn('.alert(L10n.text("Remove selected history and its cached content?"), isPresented: $confirmsClearHistory)', home)
        self.assertEqual(home.count(".contextMenu { tabletHistorySourceMenu(entry) }"), 2)
        self.assertIn("HistoryEntryMenu(entry: entry, onContinueWatching: true)", home)
        menu = read("App/PlaybackHistoryView.swift").split("struct HistoryEntryMenu: View", 1)[1]
        for action in ("Show Details", "Change Source", "FavoriteMenuButton", "WatchedMenuButtons", "Remove from Continue Watching", "Remove from history"):
            self.assertIn(action, menu)
        history = read("Sources/TVCore/PlaybackHistory.swift")
        self.assertIn("old.leftContinueWatching != true", history)
        self.assertIn("$0.leftContinueWatching != true", history)

    def test_selected_official_guards(self):
        self.assertIn("($0.finished ?? $0.created) < cutoff", read("Sources/TVCore/Downloads.swift"))
        self.assertIn("savedSize(of:", read("Sources/TVCore/DownloadTransfer.swift"))
        self.assertIn("await player.read", read("App/MPVPlayback.swift"))
        self.assertIn("stranded_promise", read("Sources/TVCore/ScriptRuntime.swift"))
        self.assertIn("keepDamaged(data, of: file, log: log)", read("Sources/TVCore/PlaybackHistoryPersistence.swift"))
        self.assertIn("lock.withLock { pending.removeAll()", read("Sources/TVCore/Diagnostics.swift"))

    def test_detail_rating_identity_cannot_reenter_poster_resolution(self):
        # Keep the reported SIGSEGV cycle broken: rating -> followItem -> poster -> rating.
        view = read("App/DiscoverDetailView.swift")
        identity = view.split("private var seasonRatingTitle: CatalogRatingTitle?", 1)[1].split(
            "private var displayedDoubanScore:", 1)[0]
        identity = "\n".join(line for line in identity.splitlines() if not line.strip().startswith("//"))
        for forbidden in ("followItem", "doubanChoiceKey", "doubanPoster", "fallbackDouban", "usesDoubanItem",
                          "displayedDoubanScore"):
            self.assertNotIn(forbidden, identity)
        self.assertIn("CatalogRatingTitle(item, details: details, season: current, seasonYear: seasonYear)", identity)
        self.assertIn('?? doubanPoster', view.split("private var followItem:", 1)[1].split("private func loadAiring", 1)[0])

    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler unavailable")
    def test_actual_rating_identity_initializers(self):
        source = read("App/TMDBViews.swift")
        declaration = source.split("struct CatalogRatingTitle: Hashable, Sendable {", 1)[1].split(
            "    func doubanScore()", 1)[0]
        code = """import Foundation
enum TMDBMatch {
    enum MediaType: Hashable, Sendable { case tv, movie }
    struct Details { let id: Int; let mediaType: MediaType; let name: String
        let originalName: String; let year: Int? }
}
enum TMDBCatalog {
    struct Item { let id: Int; let mediaType: TMDBMatch.MediaType; let name: String
        let originalName: String; let year: Int? }
}
struct CatalogRatingTitle: Hashable, Sendable {""" + declaration + """}
let card = TMDBCatalog.Item(id: 7, mediaType: .tv, name: "Card", originalName: "Original", year: 2023)
let detail = TMDBMatch.Details(id: 7, mediaType: .tv, name: "Updated", originalName: "Updated original", year: 2024)
let season = CatalogRatingTitle(card, details: detail, season: 2, seasonYear: 2025)
precondition(season.id == 7 && season.type == .tv && season.name == "Updated" && season.originalName == "Updated original")
precondition(season.season == 2 && season.year == 2025)
let noDetail = CatalogRatingTitle(card, season: 1, seasonYear: 2023)
precondition(noDetail.name == "Card" && noDetail.originalName == "Original" && noDetail.year == 2023)
let blank = TMDBMatch.Details(id: 7, mediaType: .tv, name: "", originalName: "", year: nil)
precondition(CatalogRatingTitle(card, details: blank, season: 1).name == "Card")
precondition(CatalogRatingTitle(card, details: blank, season: 1).year == nil)
precondition(CatalogRatingTitle(card).year == 2023)
precondition(CatalogRatingTitle(card, details: detail).year == 2024)
precondition(CatalogRatingTitle(detail).name == "Updated")
"""
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory)
            (path / "main.swift").write_text(code, encoding="utf-8")
            subprocess.run(["swiftc", "-swift-version", "6", str(path / "main.swift"), "-o", str(path / "check")], check=True)
            subprocess.run([str(path / "check")], check=True)

    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler unavailable")
    def test_real_cooldown_behavior(self):
        source = read("Sources/TVCore/TMDBMatch.swift")
        failure = source.split("public struct Failure: LocalizedError, Equatable {", 1)[1].split("    /// Asks the Worker", 1)[0]
        cooldown = source.split("struct TMDBReadCooldown {", 1)[1].split("/// One request/endpoint cooldown", 1)[0]
        code = """import Foundation
public enum TMDBMatch { public struct Failure: LocalizedError, Equatable {""" + failure + """}
struct TMDBReadCooldown {""" + cooldown + """
let now = Date(timeIntervalSince1970: 1000)
let reset = now.addingTimeInterval(60)
let details = URL(string: "https://example.com/details?id=1")!
let otherDetails = URL(string: "https://example.com/details?id=2")!
let featured = URL(string: "https://example.com/catalog?feed=featured")!
let trending = URL(string: "https://example.com/catalog?feed=trending")!
var gate = TMDBReadCooldown()
let daily = TMDBMatch.Failure(code: "http", message: "HTTP 429", resetsAt: reset)
gate.record(daily, for: details)
precondition(gate.failure(for: otherDetails, now: now) == daily)
precondition(gate.failure(for: featured, now: now) == nil)
let temporary = TMDBMatch.Failure(code: "http", message: "HTTP 429", retryAt: reset)
gate.record(temporary, for: featured)
precondition(gate.failure(for: featured, now: now) == temporary)
precondition(gate.failure(for: trending, now: now) == nil)
precondition(gate.failure(for: details, now: reset) == nil)
precondition(gate.failure(for: featured, now: reset) == nil)
"""
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory)
            (path / "main.swift").write_text(code)
            subprocess.run(["swiftc", "-swift-version", "6", str(path / "main.swift"), "-o", str(path / "check")], check=True)
            subprocess.run([str(path / "check")], check=True)

if __name__ == "__main__":
    unittest.main()
