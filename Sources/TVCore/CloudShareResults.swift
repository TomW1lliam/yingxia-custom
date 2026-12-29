import Foundation

/// A share is a resource, not an episode. Recognition is deliberately limited to known share
/// hosts and paths; a web player, arbitrary URL or opaque plugin id is not guessed to be a share.
public enum CloudShareProvider: String, CaseIterable, Sendable, Hashable {
    case quark, uc, aliyun, baidu, pan115, pan123, xunlei, tianyi
    public var title: String {
        switch self {
        case .quark: "夸克网盘"
        case .uc: "UC网盘"
        case .aliyun: "阿里云盘"
        case .baidu: "百度网盘"
        case .pan115: "115网盘"
        case .pan123: "123云盘"
        case .xunlei: "迅雷云盘"
        case .tianyi: "天翼云盘"
        }
    }
    public var mark: String {
        switch self {
        case .quark: "夸"
        case .uc: "UC"
        case .aliyun: "阿"
        case .baidu: "百"
        case .pan115: "115"
        case .pan123: "123"
        case .xunlei: "雷"
        case .tianyi: "天"
        }
    }
    public static func recognize(_ address: String) -> Self? {
        guard let url = URLComponents(string: address), let scheme = url.scheme?.lowercased(),
              ["https", "http"].contains(scheme), url.user == nil, url.password == nil,
              let host = url.host?.lowercased() else { return nil }
        let path = url.path.split(separator: "/").map(String.init)
        let share = path.count >= 2 && path[0] == "s"
        switch host {
        case "pan.quark.cn": return share ? .quark : nil
        case "drive.uc.cn": return share ? .uc : nil
        case "www.aliyundrive.com", "aliyundrive.com", "www.alipan.com", "alipan.com": return share ? .aliyun : nil
        case "pan.baidu.com", "yun.baidu.com": return share ? .baidu : nil
        case "115.com", "www.115.com": return share ? .pan115 : nil
        case "123pan.com", "www.123pan.com", "www.123912.com", "www.123865.com": return share ? .pan123 : nil
        case "pan.xunlei.com": return share ? .xunlei : nil
        case "cloud.189.cn":
            if share || (path.count >= 2 && path[0] == "t") { return .tianyi }
            return nil
        default: return nil
        }
    }
}

/// Preserve the reported text; a zone-less timestamp is used as a wall-clock sorting key,
/// not presented as a converted instant. No current-date or filename guessing.
public struct CloudShareTimestamp: Hashable, Sendable {
    public let display: String
    public let sortDate: Date

    public init?(_ value: String?) {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: text) {
            self.display = text; self.sortDate = date; return
        }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: text) {
            self.display = text; self.sortDate = date; return
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = TimeZone(secondsFromGMT: 0)
        format.isLenient = false
        for pattern in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            format.dateFormat = pattern
            if let date = format.date(from: text), format.string(from: date) == text {
                self.display = text; self.sortDate = date; return
            }
        }
        // Timestamp fields sometimes carry Unix seconds or milliseconds. A 10/13 digit value
        // within a reasonable calendar range is accepted; present UTC explicitly.
        if (text.count == 10 || text.count == 13), text.allSatisfy({ $0.isASCII && $0.isNumber }), let raw = Double(text) {
            let date = Date(timeIntervalSince1970: text.count == 13 ? raw / 1000 : raw)
            if date.timeIntervalSince1970 >= 946684800 && date.timeIntervalSince1970 < 4102444800 {
                format.dateFormat = "yyyy-MM-dd HH:mm:ss 'UTC'"
                self.display = format.string(from: date); self.sortDate = date; return
            }
        }
        return nil
    }
}

public struct CloudShareResource: Identifiable, Hashable, Sendable {
    /// Local list identity; the original Video/Episode IDs and addresses are kept separately for playback.
    public let id: String
    public let title: String
    public let shareURL: String
    public let provider: CloudShareProvider
    public let updated: CloudShareTimestamp?

    public init?(id: String, title: String, shareURL: String, updated: String? = nil) {
        guard !id.isEmpty, let provider = CloudShareProvider.recognize(shareURL) else { return nil }
        self.id = id; self.title = title; self.shareURL = shareURL
        self.provider = provider; self.updated = CloudShareTimestamp(updated)
    }
}

public struct CloudShareGroup: Identifiable, Equatable, Sendable {
    public var id: CloudShareProvider { provider }
    public let provider: CloudShareProvider
    public let resources: [CloudShareResource]
}

/// Pure grouping scoped to one source response. An ordinary catalog detail must keep its existing behavior:
/// only switch when every returned entry is explicitly recognized and there are at least two distinct shares.
public enum CloudShareResults {
    public static func groups(_ entries: [CloudShareResource?]) -> [CloudShareGroup]? {
        guard entries.count > 1, entries.allSatisfy({ $0 != nil }) else { return nil }
        var linksByID: [String: String] = [:]
        var byLink: [String: CloudShareResource] = [:]
        var order: [String] = []
        for entry in entries.compactMap({ $0 }) {
            // A reused ID pointing to different shares would make the next detail request ambiguous.
            if let prior = linksByID[entry.id], prior != entry.shareURL { return nil }
            linksByID[entry.id] = entry.shareURL
            if let previous = byLink[entry.shareURL] {
                if let date = entry.updated?.sortDate,
                   previous.updated.map({ date > $0.sortDate }) ?? true {
                    byLink[entry.shareURL] = entry
                }
            } else {
                order.append(entry.shareURL)
                byLink[entry.shareURL] = entry
            }
        }
        guard order.count > 1 else { return nil }
        let distinct = order.compactMap { byLink[$0] }
        return CloudShareProvider.allCases.compactMap { provider in
            let resources = distinct.enumerated().filter { $0.element.provider == provider }.sorted { a, b in
                switch (a.element.updated?.sortDate, b.element.updated?.sortDate) {
                case let (left?, right?) where left != right: return left > right
                case (_?, nil): return true
                case (nil, _?): return false
                default: return a.offset < b.offset
                }
            }.map { $0.element }
            return resources.isEmpty ? nil : CloudShareGroup(provider: provider, resources: resources)
        }
    }
}
