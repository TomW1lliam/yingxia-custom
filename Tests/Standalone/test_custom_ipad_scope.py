"""Portable guards for the custom iPad boundary and native cache reuse."""
import hashlib
import pathlib
import re
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class CustomIPadScope(unittest.TestCase):
    def read(self, path):
        return (ROOT / path).read_text()

    def test_reuse_exact_legacy_media_cache(self):
        for component, product, env in (
            ("ffmpeg", "FFmpeg", "TVBOX_FFMPEG_CACHE"),
            ("libass", "LibASS", "TVBOX_LIBASS_CACHE"),
        ):
            with self.subTest(component=component), tempfile.TemporaryDirectory() as directory:
                work = pathlib.Path(directory)
                scripts = work / "Scripts"
                scripts.mkdir()
                script = scripts / f"build-apple-{component}.sh"
                source = self.read(f"Scripts/{script.name}")
                script.write_text(source)
                recipe = re.search(r"^# RECIPE$.*?^# END$\n", source, re.M | re.S).group()
                legacy = re.sub(r"^# CUSTOM DEVICE BEGIN$.*?^# CUSTOM DEVICE END$\n", "", recipe, flags=re.M | re.S)
                signature = hashlib.sha256(legacy.encode()).hexdigest()[:16]
                xcframework = work / "cache" / signature / f"{product}.xcframework"
                xcframework.mkdir(parents=True)
                (xcframework / "Info.plist").touch()
                subprocess.run(["env", "TVBOX_APPLE_PLATFORM=ios", f"{env}={work / 'cache'}", "bash", str(script)], check=True)
                self.assertEqual((work / "build" / product / xcframework.name).resolve(), xcframework.resolve())

    def test_cache_and_core_preserved(self):
        view = self.read("App/CacheSettingsView.swift")
        self.assertIn("allCases // Legacy caches", view)
        for case in ("songs", "comicPages", "comics", "books", "voices", "models", "downloadedSubtitles", "generatedSubtitles", "speechModel", "preparedPlugins", "legacyMusicDownloads", "legacyReaderCache"):
            self.assertRegex(view, rf"case \s*\.{case}:")
        store = self.read("App/Store.swift")
        self.assertIn("case .alist(let servers)", store)
        self.assertIn(".videoOnly()", store)
        self.assertIn("customVideoBackup()", store)
        self.assertNotIn("session.scrobblesToTrakt = store.profile.isMain", self.read("App/PlayerView.swift"))

    def test_community_and_holiday_scope(self):
        self.assertIn("Audience.notes(", self.read("App/DiscoverTitleNotes.swift"))
        self.assertNotIn("AudienceProfileView(id:", self.read("App/DiscoverTitleNotes.swift"))
        self.assertIn("Audience.popular(", self.read("App/DiscoverView.swift"))
        self.assertIn("Audience.commented(", self.read("App/DiscoverView.swift"))
        self.assertIn("var tab: HolidayTab.Place? { nil }", self.read("App/Festivals.swift"))
        self.assertIn("ColorThemes.shared.wear", self.read("App/Festivals.swift"))

    def test_search_and_navigation(self):
        search = self.read("App/DiscoveryView.swift")
        self.assertIn('search.trending.singleColumn', search)
        self.assertIn("SearchHistoryTags(queries: history", search)
        tags = self.read("App/SearchHistoryTags.swift")
        self.assertIn("Button { search(query) }", tags)
        self.assertIn("Button { remove(query) }", tags)
        self.assertIn("struct SearchTagFlow: SwiftUI.Layout", tags)
        self.assertEqual(tags.count("subviews: SwiftUI.LayoutSubviews"), 3)
        self.assertIn("AppSection.customExcluded", self.read("App/MoreView.swift"))

    def test_device_libass_archive_matches_recipe(self):
        script = self.read("Scripts/build-apple-libass.sh")
        self.assertIn('-o "$prefix/libASS.a"', script)
        self.assertIn('-library "$WORK/install-ios/libASS.a"', script)
        self.assertNotIn('install-ios/libLibASS.a', script)

    def test_native_scope(self):
        script = self.read("Scripts/build-custom-ipad.sh")
        self.assertIn("export TVBOX_APPLE_PLATFORM=ios", script)
        self.assertIn("build-custom-ipad-onnx.sh", script)
        self.assertIn("MPV_SLICES", script)
        self.assertIn("AETHER_SLICES", script)
        self.assertNotIn("mlx-swift", self.read("Package.swift"))
        self.assertIn("AETHER", script)
        ios = self.read("project.yml").split("  TVBox-iOS:\n", 1)[1].split("\n  TVBox-", 1)[0]
        self.assertNotIn("Widgets/Shared", ios)
        self.assertNotIn("embed-threert.sh", ios)
        self.assertIn("CustomOtherCache.finishBeforeLaunch()", self.read("App/TVBoxApp.swift"))
        self.assertIn("CustomOtherCache.schedule()", self.read("App/CacheSettingsView.swift"))


if __name__ == "__main__":
    unittest.main()
