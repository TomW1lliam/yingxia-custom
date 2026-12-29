import Foundation
import Testing
@testable import TVCore

private let origin = URL(string: "https://example.invalid")!

private func makeVideo(_ id: String, _ name: String, share: String, updated: String? = nil) -> Video {
    var raw: [String: JSONValue] = ["vod_id": .string(id), "vod_name": .string(name),
                                    "vod_play_from": .string("cloud"), "vod_play_url": .string("Resource$" + share)]
    if let updated { raw["vod_time"] = .string(updated) }
    return Video(json: raw, origin: origin)!
}

@Test func shareDetailPreservesSourceIDsAndDates() {
    let one = makeVideo("opaque1", "Example A", share: "https://pan.quark.cn/s/example1", updated: "2026-12-18")
    let two = makeVideo("opaque2", "Example B", share: "https://pan.quark.cn/s/example2", updated: "2026-12-29")
    let three = makeVideo("opaque3", "Example C", share: "https://drive.uc.cn/s/example3")
    let result = CloudShareCatalogResult(entries: [one, two, three])
    #expect(result?.groups.map(\.provider) == [.quark, .uc])
    #expect(result?.groups.first?.resources.map(\.id) == ["opaque2", "opaque1"])
    #expect(result?.groups.first?.resources.first?.updated?.display == "2026-12-29")
    if let chosen = result?.groups.first?.resources.first {
        #expect(result?.video(for: chosen) == two)
    }
    #expect(one.opened(as: "another-id").updatedAt == one.updatedAt)
    #expect(one.keepingPoster(URL(string: "https://example.invalid/poster")).updatedAt == one.updatedAt)
}

@Test func ordinaryMultipleEpisodesAreNotShareResults() {
    let normal = Video(id: "episode-id", name: "Ordinary example", episodes: [
        Episode(id: "ep1", name: "01", address: "https://example.invalid/a.mp4", flag: "夸克"),
        Episode(id: "ep2", name: "02", address: "https://example.invalid/b.mp4", flag: "夸克")
    ])
    let share = makeVideo("share", "Example", share: "https://pan.quark.cn/s/example1")
    #expect(CloudShareCatalogResult(entries: [normal, share]) == nil)
    #expect(CloudShareCatalogResult(entries: [share]) == nil)
}

@Test func uniqueURLIDsAlsoGiveGroupedFolderResources() {
    let one = Video(id: "https://pan.quark.cn/s/demo1", name: "Folder A", category: "folder")
    let two = Video(id: "https://pan.quark.cn/s/demo2", name: "Folder B", category: "folder")
    let result = CloudShareCatalogResult(entries: [one, two])
    #expect(result?.groups.first?.resources.count == 2)
    if let first = result?.groups.first?.resources.first {
        #expect(result?.video(for: first)?.isFolder == true)
    }
}

@Test func nestedCategoryMetadataPreservesOriginalIDs() {
    let fields: [String: JSONValue] = [
        "vod_id": .string("video-token"),
        "vod_name": .string("Fixture film"),
        "cate": .object(["id": .string("category-token"), "filters": .object(["quality": .string("4k")])])
    ]
    let video = Video(json: fields, origin: origin)!
    #expect(video.isFolder)
    #expect(video.id == "video-token")
    #expect(video.folderTarget?.id == "category-token")
    #expect(video.folderTarget?.filters == ["quality": "4k"])
    #expect(video.opened(as: "alternate-video").folderTarget == video.folderTarget)
}
