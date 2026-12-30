import Foundation

@main
struct ReleaseCoreSmokeTests {
    static func main() {
        var fallback = SilentStallMPVFallback()
        func claim(_ value: inout SilentStallMPVFallback, automatic: Bool = true, relay: Bool = true) -> Bool {
            value.claim(automatic: automatic, mpvEnabled: true, isLive: false,
                        savedDownload: false, hasReplay: false, isRelay: relay)
        }
        precondition(!claim(&fallback, automatic: false))
        precondition(!claim(&fallback, relay: false))
        precondition(claim(&fallback))
        precondition(!claim(&fallback))
        fallback.reset()
        precondition(claim(&fallback))

        let name = "release-preflight-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else { fatalError("Unable to create test defaults") }
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("home", forKey: "launchSection")
        LastOpenedPage.remember("discover", in: defaults)
        precondition(LastOpenedPage.page(in: defaults) == nil)
        defaults.set(LastOpenedPage.value, forKey: "launchSection")
        LastOpenedPage.remember("discover", in: defaults)
        precondition(LastOpenedPage.page(in: defaults) == "discover")
        defaults.set("home", forKey: "launchSection")
        precondition(LastOpenedPage.page(in: defaults) == nil)
        precondition(EpisodeCompactTiles.isShortTitle("第 100 集"))
        precondition(!EpisodeCompactTiles.isShortTitle("a long episode title"))
        print("Release playback recovery, last page and episode grid checks passed")
    }
}
