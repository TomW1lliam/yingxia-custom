"""Regression checks for iPad live appearance, chart recovery and the unmatched Douban title."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
def read(path):
    return (ROOT / path).read_text(encoding="utf-8")

class CustomIPad177(unittest.TestCase):
    def test_live_neutral_when_no_logo_or_no_extracted_color(self):
        page = read("App/HomeView.swift").split("struct UnifiedWatchPage: View", 1)[1]
        live = page.split("if store.watchPage == .live {", 1)[1].split("guard let key = vodKey", 1)[0]
        self.assertIn("guard key.poster != nil else { return nil }", live)
        self.assertIn("liveTint.key == key", live)
        self.assertNotIn("UnifiedWatchAppearance.fallback", live)
        self.assertRegex(live, r"return nil\s*\}")
        self.assertIn("return UnifiedWatchAppearance.fallback(key, dark: scheme == .dark)", page)
        self.assertIn("Backdrop()", page)

    def test_hot_charts_cache_and_independent_completion(self):
        view = read("App/DiscoveryView.swift")
        refresh = view.split("private func updateHotBoards(force: Bool)", 1)[1].split("private func queryList", 1)[0]
        self.assertIn("missing.compactMap { SearchHotBoard.cached($0) }", refresh)
        self.assertLess(refresh.index("hotBoardData = data"), refresh.index("SearchHotBoard.load(kind, reload: force)"))
        self.assertIn("for await (kind, board) in group", refresh)
        self.assertLess(refresh.index("guard !Task.isCancelled else { group.cancelAll(); return }"),
                        refresh.index("attempts[kind.rawValue] = Date()"))
        self.assertIn("boards.removeAll { $0.kind == kind }", refresh)
        self.assertIn("if let board {", refresh)
        self.assertIn('AnswerCache.discoverKey("catalog.', view)
        self.assertIn('AnswerCache.discoverKey("douban.', view)
        self.assertIn('updatedAt: kept.fetched', view)
        self.assertIn('L10n.text("Cached")', view)
        self.assertIn('Button(L10n.text("Try Again")) { Task { await updateHotBoards(force: true) } }', view)

    def test_unmatched_title_exact_subject_data_not_a_guess(self):
        view = read("App/DiscoverView.swift").split("private struct DoubanTitleView: View", 1)[1].split("struct DiscoverLayoutEditor:", 1)[0]
        self.assertIn("else { card }", view)
        self.assertIn("guard looked, match == nil else { return }", view)
        self.assertIn("DoubanRating.subject(item.id, mediaType: item.mediaType, reload: subjectAttempt > 0)", view)
        self.assertIn("result.id == item.id, result.mediaType == item.mediaType", view)
        self.assertIn("DoubanMetadataFallback(match: subject)", view)
        self.assertIn("subjectAttempt += 1", view)
        self.assertIn("item.cover ?? subject?.poster", view)
        model = read("Sources/TVCore/DoubanRating.swift")
        self.assertIn("let preferred = mediaType ?? .movie", model)
        self.assertIn("mediaType == nil || match.mediaType == mediaType", model)
        self.assertIn("let intro: OptionalText?", model)
        self.assertIn("overview: intro?.value?", model)
        self.assertIn("ContentText.display(overview)", read("App/TMDBViews.swift"))

    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler unavailable")
    def test_executable_retry_and_lossy_metadata_parser(self):
        view = read("App/DiscoveryView.swift")
        policy = view.split("private enum SearchChartRefreshPolicy {", 1)[1].split("\n}", 1)[0]
        douban = read("Sources/TVCore/DoubanRating.swift")
        text_type = douban.split("        struct OptionalText: Decodable {", 1)[1].split("\n        }", 1)[0]
        code = "import Foundation\nenum SearchChartRefreshPolicy {" + policy + "\n}\nstruct OptionalText: Decodable {" + text_type + "\n}\n"
        code += """
let now = Date(timeIntervalSince1970: 10000)
func request(_ success: Date?, _ attempt: Date?, _ force: Bool = false) -> Bool {
    SearchChartRefreshPolicy.shouldRequest(lastSuccess: success, lastAttempt: attempt, now: now, lifetime: 10800, force: force)
}
precondition(request(nil, nil))
precondition(!request(nil, now.addingTimeInterval(-10)))
precondition(request(nil, now.addingTimeInterval(-61)))
precondition(request(nil, now, true))
precondition(!request(now.addingTimeInterval(-30), nil))
precondition(request(now.addingTimeInterval(-10801), nil))
precondition(request(now, now, true))
struct Payload: Decodable { let intro: OptionalText?; let year: String }
let decoder = JSONDecoder()
let good = try decoder.decode(Payload.self, from: Data(#"{"intro":"a verified description","year":"2027"}"#.utf8))
precondition(good.intro?.value == "a verified description")
let bad = try decoder.decode(Payload.self, from: Data(#"{"intro":["bad"],"year":"2027"}"#.utf8))
precondition(bad.intro?.value == nil && bad.year == "2027")
let missing = try decoder.decode(Payload.self, from: Data(#"{"year":"2027"}"#.utf8))
precondition(missing.intro == nil && missing.year == "2027")
"""
        with tempfile.TemporaryDirectory() as folder:
            source = pathlib.Path(folder) / "main.swift"
            binary = pathlib.Path(folder) / "checks"
            source.write_text(code, encoding="utf-8")
            subprocess.run(["swiftc", "-swift-version", "6", str(source), "-o", str(binary)], check=True)
            subprocess.run([str(binary)], check=True)

if __name__ == "__main__":
    unittest.main()
