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
