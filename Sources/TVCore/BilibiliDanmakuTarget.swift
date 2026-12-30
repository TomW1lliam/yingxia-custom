import Foundation

/// Identifies the Bilibili video for read-only danmaku lookup.
public enum BilibiliDanmakuTarget: Sendable, Equatable {
    /// The part the Bilibili source plays.
    case part(aid: Int, cid: Int)
    /// The page the comments of another source's video were read from, and how far the viewer moved them (seconds).
    case page(URL, offset: Double)

    /// Nil for another platform's page, or an address that names no video.
    public init?(page: URL, offset: Double) {
        guard Self.lookup(page) != nil else { return nil }
        self = .page(page, offset: offset)
    }

    /// Kept for existing settings compatibility; external publishing is disabled in the custom build.
    public static let enabledKey = "danmakuSendBilibili"
    public static var sender: String? { nil }

    public func send(_ text: String, at seconds: Double, color: UInt32) async throws {
        throw TVError.unsupported("External danmaku publishing is disabled.")
    }

    /// The same part its comments are read from (`PlatformDanmaku`): the episode, or a video's first part.
    func video(http: DanmakuHTTP = .init()) async throws -> (aid: Int, cid: Int)? {
        switch self {
        case .part(let aid, let cid): return (aid, cid)
        case .page(let page, _):
            guard let (address, episode) = Self.lookup(page) else { return nil }
            var request = URLRequest(url: address, timeoutInterval: 15)
            Bilibili.mediaHeaders.forEach { request.setValue($1, forHTTPHeaderField: $0) }
            let reply = try JSONDecoder().decode([String: JSONValue].self, from: await http.send(request))
            let found = episode.map { id in reply["result"]?.object?["episodes"]?.array?.compactMap(\.object).first { $0["id"]?.int == id } } ?? reply["data"]?.object
            guard let aid = found?["aid"]?.int, let cid = found?["cid"]?.int, aid > 0, cid > 0 else { return nil }
            return (aid, cid)
        }
    }

    private static func lookup(_ page: URL) -> (address: URL, episode: Int?)? {
        guard page.host()?.lowercased() == "www.bilibili.com" else { return nil }
        if let match = page.path.prefixMatch(of: /\/bangumi\/play\/ep([0-9]+)/), let episode = Int(match.1) {
            return (URL(string: "https://api.bilibili.com/pgc/view/web/season?ep_id=\(episode)")!, episode)
        }
        if let match = page.path.prefixMatch(of: /\/video\/(BV[0-9A-Za-z]+)/) {
            return (URL(string: "https://api.bilibili.com/x/web-interface/view?bvid=\(match.1)")!, nil)
        }
        return nil
    }
}
