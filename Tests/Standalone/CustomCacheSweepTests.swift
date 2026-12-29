import Foundation
@main enum CustomCacheSweepTests {
    static func main() {
        let root = URL(fileURLWithPath: "/tmp/example/Library/Caches", isDirectory: true)
        precondition(CustomOtherCache.includes(root.appendingPathComponent("FestivalAssets/a.webp").path, root: root))
        for protected in ["EmbeddedPlugins/profile/account.json", "YingxiaMedia-v1/index.sqlite", "Downloads/a.mp4", "com.example/Cache.db", "Cookies/login"] {
            precondition(!CustomOtherCache.includes(root.appendingPathComponent(protected).path, root: root))
        }
        precondition(!CustomOtherCache.includes("/tmp/example/Library/Application Support/secret", root: root))
        print("Cache classification tests passed")
    }
}
