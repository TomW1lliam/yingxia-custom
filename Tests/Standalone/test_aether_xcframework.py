#!/usr/bin/env python3
"""Regression tests for the Aether XCFramework device-only packaging."""
import importlib.util
import pathlib
import plistlib
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("aether_copy", ROOT / "Scripts/copy-aether-xcframework.py")
aether = importlib.util.module_from_spec(spec)
spec.loader.exec_module(aether)


def entry(identifier, platform, arches, variant=None):
    item = {"LibraryIdentifier": identifier, "LibraryPath": "Test.framework",
            "SupportedArchitectures": arches, "SupportedPlatform": platform}
    if variant:
        item["SupportedPlatformVariant"] = variant
    return item


class SliceTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.temp.name)
        self.source = self.root / "Test.xcframework"
        self.entries = [
            entry("ios-arm64", "ios", ["arm64"]),
            entry("ios-arm64_x86_64-simulator", "ios", ["arm64", "x86_64"], "simulator"),
            entry("tvos-arm64", "tvos", ["arm64"]),
            entry("macos-arm64_x86_64", "macos", ["arm64", "x86_64"]),
            entry("xros-arm64", "xros", ["arm64"]),
        ]
        self.source.mkdir()
        self.write_entries(self.entries)
        (self.source / "LICENSE").write_text("fixture")
        for item in self.entries:
            framework = self.source / item["LibraryIdentifier"] / item["LibraryPath"]
            framework.mkdir(parents=True)
            (framework / "Test").write_bytes(b"fixture")

    def tearDown(self):
        self.temp.cleanup()

    def write_entries(self, entries):
        (self.source / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": entries}))

    def test_ios_device_only(self):
        destination = self.root / "ios.xcframework"
        aether.copy_xcframework(self.source, destination, "ios")
        info = plistlib.loads((destination / "Info.plist").read_bytes())
        self.assertEqual(info["AvailableLibraries"], self.entries[:1])
        self.assertEqual({p.name for p in destination.iterdir()}, {"Info.plist", "LICENSE", "ios-arm64"})
        self.assertTrue((destination / "ios-arm64/Test.framework/Test").is_file())
        aether.verify(destination, "ios")

    def test_all_preserves_upstream_supported_platforms(self):
        destination = self.root / "all.xcframework"
        aether.copy_xcframework(self.source, destination, "all")
        info = plistlib.loads((destination / "Info.plist").read_bytes())
        self.assertEqual(info["AvailableLibraries"], self.entries[:-1])
        self.assertFalse((destination / "xros-arm64").exists())
        aether.verify(destination, "all")

    def test_missing_or_ambiguous_device_slice_fails(self):
        for entries in [self.entries[1:], self.entries + [entry("ios-arm64-duplicate", "ios", ["arm64"])]]:
            self.write_entries(entries)
            with self.assertRaises(ValueError):
                aether.copy_xcframework(self.source, self.root / "bad.xcframework", "ios")

    def test_untrimmed_cache_fails_verification(self):
        with self.assertRaises(ValueError):
            aether.verify(self.source, "ios")

    def test_incomplete_framework_is_rejected(self):
        (self.source / "ios-arm64/Test.framework/Test").unlink()
        with self.assertRaises(ValueError):
            aether.copy_xcframework(self.source, self.root / "incomplete.xcframework", "ios")


if __name__ == "__main__":
    unittest.main()
