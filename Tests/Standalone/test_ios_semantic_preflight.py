"""Ensure the preflight covers app sources and the known cross-file regression."""
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class IOSSemanticPreflightTests(unittest.TestCase):
    def test_removed_profile_keeps_layout_contract(self):
        profile = (ROOT / "App/AudienceProfileView.swift").read_text()
        enum = profile.split("    enum Metrics {", 1)[1].split("\n    }", 1)[0]
        definitions = set(re.findall(r"\b(\w+):\s*CGFloat\s*=", enum))
        calls = {name for source in (ROOT / "App").rglob("*.swift")
                 for name in re.findall(r"AudienceProfileView\.Metrics\.(\w+)", source.read_text(encoding="utf-8"))}
        self.assertIn("poster", calls)
        self.assertIn("heading", calls)
        self.assertLessEqual(calls, definitions)
        self.assertIn("var body: some View { EmptyView() }", profile)
        # Actual cross-file use of the retained declaration, checked by Swift on Linux.
        with tempfile.TemporaryDirectory() as directory:
            directory = pathlib.Path(directory)
            declaration = directory / "Profile.swift"
            caller = directory / "Caller.swift"
            declaration.write_text("import Foundation\nstruct AudienceProfileView { enum Metrics {" + enum + "\n} }\n")
            caller.write_text("import Foundation\nfunc check() -> [CGFloat] { [" +
                              ", ".join("AudienceProfileView.Metrics." + name for name in sorted(calls)) + "] }\n")
            subprocess.run(["swiftc", "-swift-version", "6", "-typecheck", str(declaration), str(caller)], check=True)

    def test_observable_store_initializes_saved_page_without_reading_self(self):
        store = (ROOT / "App/Store.swift").read_text(encoding="utf-8")
        initializer = store.split("    init(defaults: UserDefaults = .standard) {", 1)[1]
        # Use the real initialization statements, not a separately implemented approximation.
        start = initializer.index("        launchesOnLastPage = LastOpenedPage.isChosen(library.defaults)")
        end = initializer.index("        launchRecommendationSourceID =", start)
        statements = initializer[start:end]
        fixture = """
import Foundation
import Observation
enum AppSection: String {
    case home = "Watch Now"
    case live = "Live TV"
}
@MainActor @Observable final class TestStore {
    private(set) var launchesOnLastPage = false
    private var openedOnLastPage: AppSection?
    @ObservationIgnored private var lastOpenablePage: AppSection?
    private var stillUninitialized: Int
    init(defaults: UserDefaults) {
        let library = (defaults: defaults, playback: defaults)
""" + statements + """
        stillUninitialized = 1
    }
    func check(_ expected: AppSection?, _ chosen: Bool) {
        precondition(launchesOnLastPage == chosen)
        precondition(openedOnLastPage == expected)
        precondition(lastOpenablePage == expected)
        precondition(stillUninitialized == 1)
    }
}
let name = "yingxia.preflight." + UUID().uuidString
let defaults = UserDefaults(suiteName: name)!
defaults.set(LastOpenedPage.value, forKey: "launchSection")
LastOpenedPage.remember(AppSection.live.rawValue, in: defaults)
TestStore(defaults: defaults).check(.live, true)
LastOpenedPage.remember(AppSection.home.rawValue, in: defaults)
TestStore(defaults: defaults).check(.home, true)
defaults.set("obsolete-page", forKey: "lastOpenedPage")
TestStore(defaults: defaults).check(nil, true)
defaults.set(AppSection.home.rawValue, forKey: "launchSection")
TestStore(defaults: defaults).check(nil, false)
defaults.removePersistentDomain(forName: name)
"""
        with tempfile.TemporaryDirectory() as directory:
            directory = pathlib.Path(directory)
            main = directory / "main.swift"
            executable = directory / "store-init"
            main.write_text(fixture, encoding="utf-8")
            # -typecheck alone can miss definite-initialization errors raised during SIL generation.
            subprocess.run(["swiftc", "-swift-version", "6", str(ROOT / "Sources/TVCore/LastOpenedPage.swift"),
                            str(main), "-o", str(executable)], check=True)
            subprocess.run([str(executable)], check=True)

    def test_cover_shape_cross_file_contract(self):
        glass = (ROOT / "App/GlassKit.swift").read_text(encoding="utf-8")
        core = (ROOT / "Sources/TVCore/CoverShapePreference.swift").read_text(encoding="utf-8")
        self.assertIn("coverShapeChoice.letterboxShape(for: shape).map { CGFloat($0) }", glass)
        self.assertIn("public func letterboxShape(for frameShape: Double) -> Double?", core)

    def test_cover_shape_preference_compiles_and_preserves_layout(self):
        # Compile the real production preference and the actual expression from GlassKit;
        # -parse alone cannot detect an omitted member in a selectively backported API.
        glass = (ROOT / "App/GlassKit.swift").read_text(encoding="utf-8")
        expression = re.search(r"shape: (coverShapeChoice\.letterboxShape\(for: shape\)\.map \{ CGFloat\(\$0\) \})", glass)
        self.assertIsNotNone(expression)
        cover = (ROOT / "Sources/TVCore/CoverShape.swift").read_text(encoding="utf-8")
        poster = re.search(r"public static let poster = ([^\n]+)", cover)
        self.assertIsNotNone(poster)
        fixture = """
import Foundation
enum CoverShape { static let poster = """ + poster.group(1) + """ }
enum L10n {
    static func text(_ key: String, language: String? = nil) -> String { key }
}
func actualCaller(_ coverShapeChoice: CoverShapePreference, shape: Double) -> CGFloat? {
    """ + expression.group(1) + """
}
for choice in CoverShapePreference.allCases {
    for shape in [2.0 / 3.0, 1.0, 4.0 / 3.0, 16.0 / 9.0] {
        precondition(actualCaller(choice, shape: shape) == CGFloat(shape))
    }
}
precondition(CoverShapePreference.automatic.shape(nil) == CoverShape.poster)
precondition(CoverShapePreference.landscape.shape(CoverShape.poster) == 16.0 / 9.0)
precondition(CoverShapePreference.landscape.shape(4.0 / 3.0) == 4.0 / 3.0)
precondition(CoverShapePreference(stored: "unknown") == .automatic)
"""
        with tempfile.TemporaryDirectory() as directory:
            directory = pathlib.Path(directory)
            main = directory / "main.swift"
            main.write_text(fixture, encoding="utf-8")
            executable = directory / "cover-shape"
            subprocess.run(["swiftc", "-swift-version", "6",
                            str(ROOT / "Sources/TVCore/CoverShapePreference.swift"),
                            str(main), "-o", str(executable)], check=True)
            subprocess.run([str(executable)], check=True)

    def test_generated_spec_matches_real_project(self):
        with tempfile.TemporaryDirectory() as directory:
            output = pathlib.Path(directory) / "preflight.yml"
            subprocess.run([sys.executable, str(ROOT / "Scripts/make-ios-semantic-preflight.py"),
                            "--project", str(ROOT / "project.yml"), str(output)], check=True)
            spec = output.read_text()
            for required in ("type: framework.static", "platform: iOS", "- path: App",
                             "- package: TVCore", "path: Packages/TVCore",
                             "- path: Config/iOS/Assets.xcassets", "- path: Config/AppIcons.xcassets",
                             "SWIFT_VERSION: '6.0'", "AETHER_CONDITION_0: NO_AETHER",
                             "MACH_O_TYPE: staticlib", "ARCHS: arm64"):
                self.assertIn(required, spec)
            self.assertNotIn("Runtime/AppleRuntime/Native/", spec)
            self.assertNotIn("postBuildScripts:", spec)

    def test_no_heavy_build_in_semantic_only_mode(self):
        workflow = (ROOT / ".github/workflows/custom-ipad.yml").read_text()
        self.assertIn("[ios-preflight]", workflow)
        self.assertIn("semantic_only:", workflow)
        self.assertIn("ipad-ios-semantic-v1-", workflow)
        self.assertIn('&& [ "$SEMANTIC_ONLY" != true ]', workflow)
        for name in ("Validate or build Java runtime", "Validate or build Python runtime",
                     "Prepare source hosts and prebuilt Node", "Build AetherEngine for iPad ARM64",
                     "Compile custom app and verify unsigned device IPA", "Upload unsigned IPA"):
            block = workflow.split("      - name: " + name, 1)[1].split("      - name: ", 1)[0]
            self.assertIn("if: env.SEMANTIC_ONLY != 'true'", block)
        script = (ROOT / "Scripts/preflight-ios-app.sh").read_text()
        self.assertIn("xcodebuild -project", script)
        self.assertIn("SWIFT_OPTIMIZATION_LEVEL=-Onone", script)
        self.assertIn("test -s", script)
        self.assertNotIn("-dry-run", script.replace("# A real semantic compile (not a parse/dry-run)", ""))


if __name__ == "__main__":
    unittest.main()
