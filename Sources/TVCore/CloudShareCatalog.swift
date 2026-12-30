import Foundation

/// The category identifier supplied by a source separately from its public video ID.
public struct CatalogFolderTarget: Hashable, Codable, Sendable {
    public let id: String
    public let filters: [String: String]
    public init?(id: String?, filters: [String: String] = [:]) {
        guard let id, !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.id = id
        self.filters = filters
    }
}

/// A provider directory as returned by the source (which may use an opaque, signed ID).
/// Only an exact provider label, optionally followed by a count, is considered a provider.
public struct CloudShareFolderLabel: Hashable, Sendable {
    public let name: String
    public let provider: CloudShareProvider?
    public let count: Int?

    public init(_ title: String) {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var name = text
        var count: Int? = nil
        if let suffix = text.range(of: #"\s*[（(]\s*[0-9]+\s*(?:个资源)?\s*[）)]$"#, options: .regularExpression) {
            let number = text[suffix].filter(\.isNumber)
            count = Int(number)
            name = String(text[..<suffix.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        self.name = name
        self.count = count
        switch name.lowercased() {
        case "夸克", "夸克网盘", "quark", "quark drive": provider = .quark
        case "uc", "uc网盘", "uc云盘", "uc drive": provider = .uc
        case "阿里", "阿里云", "阿里云盘", "aliyun", "alipan": provider = .aliyun
        case "百度", "百度网盘", "baidu": provider = .baidu
        case "115", "115网盘", "115云盘", "115 drive": provider = .pan115
        case "123", "123盘", "123云盘", "123网盘", "123pan": provider = .pan123
        case "迅雷", "迅雷云盘", "迅雷网盘", "xunlei": provider = .xunlei
        case "天翼", "天翼云盘", "天翼网盘", "tianyi", "189": provider = .tianyi
        default: provider = nil
        }
    }

    /// These are the source's actual provider folders, not invented direct links. Unknown labelled
    /// folders remain alongside recognized ones, so an unsupported provider is not discarded.
    public static func isProviderList(_ entries: [Video]) -> Bool {
        !entries.isEmpty && entries.allSatisfy { $0.isFolder && $0.action == nil } &&
        entries.contains { Self($0.name).provider != nil }
    }
}

/// A category response can be empty for a folder whose children instead come from the detail endpoint.
/// Exclude an echoed parent with neither new route metadata nor playback; never recurse on the same ID.
public enum CatalogFolderResolution {
    public static func page(
        _ folder: Video, page: Int = 1, permitsDetailFallback: Bool = true,
        list: @Sendable (String, Int, [String: String]) async throws -> CatalogPage,
        details: @Sendable (String) async throws -> [Video]
    ) async throws -> CatalogPage {
        let target = folder.folderTarget
        let listing = try await list(target?.id ?? folder.id, page, target?.filters ?? [:])
        guard permitsDetailFallback, page == 1, listing.videos.isEmpty else { return listing }
        try Task.checkCancellation()
        let entries = try await details(folder.id)
        let resolved = children(entries, of: folder)
        return resolved.isEmpty ? listing : CatalogPage(videos: resolved)
    }

    public static func children(_ entries: [Video], of parent: Video) -> [Video] {
        entries.filter {
            $0.id != parent.id || !$0.episodes.isEmpty ||
            ($0.folderTarget != nil && $0.folderTarget != parent.folderTarget &&
             $0.folderTarget?.id != (parent.folderTarget?.id ?? parent.id))
        }
    }
}

/// Group explicitly identified shares without inventing plugin identifiers or URLs.
public struct CloudShareCatalogResult: Sendable {
    public let groups: [CloudShareGroup]
    private let entries: [CloudShareResource: Video]

    public init?(entries: [Video]) {
        // Some catalogs return a list of resources; others place multiple share
        // URLs inside one result's play list. Keep the original player parameters.
        let candidates = entries.map(Self.resources)
        guard candidates.allSatisfy({ !$0.isEmpty }) else { return nil }
        let flattened = candidates.flatMap { $0 }
        guard let groups = CloudShareResults.groups(flattened.map { Optional($0.resource) }) else { return nil }
        self.groups = groups
        var indexed: [CloudShareResource: Video] = [:]
        for pair in flattened where indexed[pair.resource] == nil { indexed[pair.resource] = pair.video }
        self.entries = indexed
    }

    private typealias Candidate = (resource: CloudShareResource, video: Video)

    private static func resources(_ video: Video) -> [Candidate] {
        guard video.action == nil else { return [] }
        if let resource = CloudShareResource(id: video.id, title: video.name, shareURL: video.id, updated: video.updatedAt) {
            return [(resource, video)]
        }
        if video.episodes.count == 1, let episode = video.episodes.first,
           let resource = CloudShareResource(id: video.id, title: video.name, shareURL: episode.address, updated: video.updatedAt) {
            return [(resource, video)]
        }
        // Only split when every entry is an actual share URL and the names are
        // not an ordinary numbered episode collection. Other playback is unchanged.
        guard video.episodes.count > 1, !video.isFolder,
              video.episodes.allSatisfy({ CloudShareProvider.recognize($0.address) != nil }),
              !video.episodes.allSatisfy({ isNumberedEpisode($0.name) }) else { return [] }
        return video.episodes.enumerated().compactMap { index, episode in
            let name = episode.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let resource = CloudShareResource(id: video.id + "|share|" + String(index),
                                                    title: name.isEmpty ? video.name : name, shareURL: episode.address) else { return nil }
            // UI identity is local; preserve the original catalog video ID, episode
            // ID, flag and address for the original source to resolve the selection.
            let selected = Video(id: video.id, name: resource.title, poster: video.poster,
                                 posterHeaders: video.posterHeaders, year: video.year,
                                 remarks: video.remarks, synopsis: video.synopsis, episodes: [episode],
                                 category: video.category, credits: video.credits, doubanID: video.doubanID,
                                 tagIDs: video.tagIDs, durationMinutes: video.durationMinutes)
            return (resource, selected)
        }
    }

    private static func isNumberedEpisode(_ name: String) -> Bool {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return value.range(of: #"^(?:第[0-9一二三四五六七八九十百]+[集话期]|ep[ ._-]*[0-9]+|e[0-9]+|s[0-9]+e[0-9]+|[0-9]+)$"#,
                           options: .regularExpression) != nil
    }

    public func video(for resource: CloudShareResource) -> Video? { entries[resource] }
}
