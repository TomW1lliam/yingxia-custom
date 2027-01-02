"""Regression contracts and executable pure Swift checks for the next custom iPad revision."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

def read(path):
    return (ROOT / path).read_text(encoding="utf-8")

def between(path, start, end):
    return read(path).split(start, 1)[1].split(end, 1)[0]

def block(path, declaration, indent=""):
    return declaration + read(path).split(declaration, 1)[1].split("\n" + indent + "}", 1)[0] + "\n" + indent + "}"

class CustomIPad176(unittest.TestCase):
    def test_continue_watching_is_not_history_deletion(self):
        home, phone = read("App/HomeView.swift"), read("App/WatchNowPhone.swift")
        for page in (home, phone):
            self.assertIn("store.leaveContinueWatching(Set(store.continueWatching.map(\\.id)))", page)
            self.assertNotIn("store.removeHistory(Set(store.visibleHistory.map(\\.id)))", page)
        body = between("App/Store.swift", "func leaveContinueWatching(", "/// Continue Watching:")
        self.assertIn("PlaybackHistory.foldedCopies", body)
        self.assertIn("playbackHistory.leaveContinueWatching", body)
        self.assertNotIn("playbackHistory.remove(", body)
        actual = between("Sources/TVCore/PlaybackHistory.swift", "public func leaveContinueWatching(", "public func remove(")
        self.assertIn("entry.leftContinueWatching = true", actual)
        self.assertNotIn("clean(", actual)
        self.assertNotIn("entries.remove", actual)
        menu = between("App/PlaybackHistoryView.swift", "struct HistoryEntryMenu: View", "struct WatchedMenuButtons:")
        self.assertIn("if onContinueWatching", menu)
        self.assertIn("} else {\n            Button(L10n.text(\"Remove from history\")", menu)
        self.assertIn("Your playback history, progress, cached content and skip times are kept.", read("App/PlaybackHistoryView.swift"))

    def test_refresh_and_damaged_subscription_guards(self):
        store = read("App/Store.swift")
        self.assertIn("guard !Task.isCancelled, generation == profileGeneration else", store)
        loop = store.split("for (entry, result) in results {", 1)[1]
        self.assertLess(loop.index("guard subscriptions.contains"), loop.index("switch result"))
        self.assertIn("let legacyAddress = rawList == nil", store)
        self.assertIn("try Self.preserveDamagedSubscription(existing, at: destination)", store)
        self.assertIn("try protectSubscriptionCopy(entry)\n        try Self.save", store)
        self.assertIn("guard !subscriptions.isEmpty else { return }", store.split("private func saveSubscriptionList()", 1)[1])
        self.assertNotIn("defaults.set(try? JSONEncoder().encode(subscriptions)", store)
        self.assertIn("try Data(contentsOf: destination) == data", store)

    def test_account_read_failures_do_not_mutate(self):
        accounts = read("Sources/TVCore/CloudDriveAccounts.swift")
        self.assertIn("guard var accounts = try? load() else", accounts)
        self.assertIn("var accounts = try load()", accounts)
        self.assertIn("_ = try Self.load()", accounts)
        alist = read("Sources/TVCore/AList.swift")
        self.assertIn("public static func loadOrThrow()", alist)
        self.assertIn("var saved = try loadOrThrow()", alist)
        self.assertIn("guard let local = try? loadOrThrow()", alist)
        self.assertIn("guard let saved = try? AListServers.loadOrThrow()", read("Sources/TVCore/BackupLibrary.swift"))
        self.assertIn("guard savedServers != nil", read("Sources/TVCore/SignInTransfer.swift"))
        for path in ["App/CloudQRLoginView.swift", "App/XunleiSignInView.swift", "Sources/TVCore/WebSignIn.swift"]:
            self.assertNotIn("var accounts = (try? CloudDriveAccounts.load()) ??", read(path))
        self.assertIn("try CloudDriveAccounts.update", read("App/SourcesLibraryView.swift"))

    def test_reserved_keys_and_credentials(self):
        sources = read("Sources/TVCore/CloudSources.swift")
        self.assertIn("!$0.key.hasPrefix(CloudFilesSource.keyPrefix)", sources)
        self.assertIn("provenance.origin == CloudSources.current?.origin", sources)
        self.assertIn("ownSubscription ? SourceAccounts.cookie(account) : \"\"", sources)
        self.assertIn("builtInExtension(origin: origin)", read("Sources/TVCore/Models.swift"))
        dav = read("Sources/TVCore/WebDAVBackup.swift")
        self.assertIn("willPerformHTTPRedirection", dav)
        self.assertIn("WebDAVBackupClient.followsRedirect(base: base", dav)

    def test_live_and_player_integration(self):
        guide = read("App/LiveGuide.swift")
        self.assertIn("Task.detached(priority: .userInitiated)", guide)
        self.assertIn("if let entry = prepared[channel.id] { return entry }", guide)
        self.assertIn("result[channel.id] = .some(schedule(for: channel))", read("Sources/TVCore/ProgramGuide.swift"))
        self.assertIn("let list = channelGroups()", read("App/LiveView.swift"))
        self.assertIn("SinglePlaylistSubscriptionPage(address: entry.address)", read("App/SourcesLibraryView.swift"))
        self.assertIn("store.liveSources.first", read("App/SourcesLibraryView.swift"))
        player = read("App/MobilePlayer.swift")
        self.assertIn("edgeBack: !inline && !locked && !pip.active ? close : nil", player)
        self.assertIn("down = touch.location(in: recognizer.view)", player)
        self.assertIn("PictureEdgeBack.begins(fromX: down.x", player)
        self.assertIn("pan.state == .ended, PictureEdgeBack.completes", player)
        self.assertIn("artworkFallbackPlaces(libraries)", read("Sources/TVCore/Emby.swift"))

    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler unavailable")
    def test_executable_gesture_epg_and_server_rules(self):
        alist = "struct AListServer { enum Kind: String { case alist, webdav }; var address: String; var root: String; var username: String; var kind: Kind?\n" + block("Sources/TVCore/AList.swift", "    static func withoutUserinfo(", "    ") + "\n}\n"
        alist += "enum AListServers {\n" + block("Sources/TVCore/AList.swift", "    static func isSame(", "    ") + "\n}\n"
        guide = """struct Channel { let id: String; let name: String; let guideID: String? }
struct Programme: Equatable { let label: String }
struct ProgramGuide {
    let schedules: [String: [Programme]]
    let exact: [String: [Programme]]
    static func key(_ name: String) -> String { name.lowercased() }
""" + block("Sources/TVCore/ProgramGuide.swift", "    public func schedule(for channel:", "    ") + "\n" + block("Sources/TVCore/ProgramGuide.swift", "    public func prepared(for channels:", "    ") + "\n}\n"
        dav = "enum WebDAVBackupClient {\n" + block("Sources/TVCore/WebDAVBackup.swift", "    static func answersChallenge(", "    ") + "\n" + block("Sources/TVCore/WebDAVBackup.swift", "    static func followsRedirect(", "    ") + "\n}\n"
        code = "import Foundation\n" + block("App/MobilePlayer.swift", "enum PictureEdgeBack {") + "\n" + alist + guide + dav + """
let a = AListServer(address: "https://alice:secret@example.com", root: "/", username: "", kind: nil)
let b = AListServer(address: "https://example.com", root: "/", username: "alice", kind: .alist)
let c = AListServer(address: "https://example.com", root: "/", username: "bob", kind: .alist)
let d = AListServer(address: "https://example.com", root: "/", username: "alice", kind: .webdav)
precondition(AListServers.isSame(a, b))
precondition(!AListServers.isSame(b, c) && !AListServers.isSame(b, d))
precondition(AListServer.withoutUserinfo(a.address) == b.address)
precondition(PictureEdgeBack.begins(fromX: 4, velocity: CGPoint(x: 600, y: 20)))
precondition(!PictureEdgeBack.begins(fromX: 90, velocity: CGPoint(x: 600, y: 0)))
precondition(!PictureEdgeBack.begins(fromX: 4, velocity: CGPoint(x: -600, y: 0)))
precondition(!PictureEdgeBack.begins(fromX: 4, velocity: CGPoint(x: 20, y: 600)))
precondition(PictureEdgeBack.completes(translation: CGPoint(x: 80, y: 10)))
precondition(!PictureEdgeBack.completes(translation: CGPoint(x: 20, y: 0)))
let base = URL(string: "https://example.com/dav")!
precondition(WebDAVBackupClient.followsRedirect(base: base, to: URL(string: "https://example.com/backup")!))
precondition(!WebDAVBackupClient.followsRedirect(base: base, to: URL(string: "https://other.example.com/backup")!))
precondition(!WebDAVBackupClient.followsRedirect(base: base, to: URL(string: "http://example.com/backup")!))
let show = Programme(label: "News")
let guide = ProgramGuide(schedules: ["news": [show]], exact: ["c1": [show]])
let channels = [Channel(id: "a", name: "Different", guideID: "c1"),
                Channel(id: "b", name: "Missing", guideID: nil)]
let table = guide.prepared(for: channels)
precondition(table["a"]! == [show])
precondition(table.keys.contains("b") && table["b"]! == nil)
"""
        with tempfile.TemporaryDirectory() as directory:
            directory = pathlib.Path(directory)
            source = directory / "main.swift"
            source.write_text(code, encoding="utf-8")
            executable = directory / "checks"
            subprocess.run(["swiftc", "-swift-version", "6", str(source), "-o", str(executable)], check=True)
            subprocess.run([str(executable)], check=True)

if __name__ == "__main__":
    unittest.main()
