import Foundation

/// A result of one CatalogClient request. Entries are retained here (not flattened into fake episodes)
/// so a selected share is handed back to the same source's folder/detail/player path.
public struct CloudShareCatalogResult: Sendable {
    public let groups: [CloudShareGroup]
    private let entries: [CloudShareResource: Video]

    public init?(entries: [Video]) {
        let candidates = entries.map(Self.resource)
        guard let groups = CloudShareResults.groups(candidates) else { return nil }
        self.groups = groups
        var indexed: [CloudShareResource: Video] = [:]
        for (video, resource) in zip(entries, candidates) {
            if let resource, indexed[resource] == nil { indexed[resource] = video }
        }
        self.entries = indexed
    }

    private static func resource(_ video: Video) -> CloudShareResource? {
        guard video.action == nil else { return nil }
        // An explicitly recognized URL can be the source's opaque id or the sole play entry.
        // A flag such as "Quark" alone is insufficient: a regular TV series can have that line.
        let share: String
        if CloudShareProvider.recognize(video.id) != nil {
            share = video.id
        } else if video.episodes.count == 1, let episode = video.episodes.first,
                  CloudShareProvider.recognize(episode.address) != nil {
            share = episode.address
        } else {
            return nil
        }
        return CloudShareResource(id: video.id, title: video.name, shareURL: share, updated: video.updatedAt)
    }

    public func video(for resource: CloudShareResource) -> Video? {
        entries[resource]
    }
}
