import Foundation

// Minimal catalog interface for a portable test of the production adapter.
public struct VideoCredit: Sendable {}
public struct Episode: Sendable {
    let id: String
    let name: String
    let address: String
    let flag: String
}
public struct Video: Sendable {
    let id: String
    let name: String
    var poster: URL? = nil
    var posterHeaders: [String: String] = [:]
    var year: String? = nil
    var remarks = ""
    var synopsis = ""
    var episodes: [Episode] = []
    var category: String? = nil
    var action: String? = nil
    var credits: [VideoCredit]? = nil
    var doubanID: String? = nil
    var tagIDs: [String: String]? = nil
    var durationMinutes: Int? = nil
    var updatedAt: String? = nil
    var folderTarget: CatalogFolderTarget? = nil
    var isFolder: Bool { category == "folder" }
}

public struct CatalogPage: Sendable {
    let videos: [Video]
    var pageCount: Int = 1
}

@main enum CloudShareCatalogStandaloneTests {
    static func main() async throws {
        let one = Episode(id: "1", name: "Resource A", address: "https://pan.quark.cn/s/example-a", flag: "plugin-original-a")
        let two = Episode(id: "2", name: "Resource B", address: "https://pan.baidu.com/s/example-b", flag: "plugin-original-b")
        let title = Video(id: "opaque-parent", name: "Test", episodes: [one, two])
        guard let grouped = CloudShareCatalogResult(entries: [title]) else { fatalError("Grouped share list not recognized") }
        precondition(grouped.groups.count == 2)
        let resource = grouped.groups[1].resources[0]
        precondition(resource.title == "Resource B" && resource.updated == nil)
        let selected = grouped.video(for: resource)!
        precondition(selected.id == title.id && selected.episodes[0].id == two.id && selected.episodes[0].flag == two.flag && selected.episodes[0].address == two.address)
        let ordinary = Video(id: "series", name: "Series", episodes: [
            Episode(id: "1", name: "第1集", address: one.address, flag: "normal"),
            Episode(id: "2", name: "第2集", address: two.address, flag: "normal")
        ])
        precondition(CloudShareCatalogResult(entries: [ordinary]) == nil)
        precondition(CloudShareCatalogResult(entries: [Video(id: "https://pan.quark.cn/s/single", name: "Single")]) == nil)
        let parent = Video(id: "opaque-title", name: "Fixture film", category: "folder",
                           folderTarget: CatalogFolderTarget(id: "category-token", filters: ["kind": "shares"]))
        let quark = Video(id: "opaque-quark", name: "夸克 (2)", category: "folder")
        let baidu = Video(id: "opaque-baidu", name: "百度（1）", category: "folder")
        let unknown = Video(id: "opaque-unknown", name: "mobile (1)", category: "folder")
        let nested = try await CatalogFolderResolution.page(parent, list: { id, page, filters in
            precondition(id == "category-token" && page == 1 && filters == ["kind": "shares"])
            return CatalogPage(videos: [])
        }, details: { id in
            precondition(id == "opaque-title")
            return [parent, quark, baidu, unknown]
        })
        precondition(nested.videos.map(\.id) == ["opaque-quark", "opaque-baidu", "opaque-unknown"])
        precondition(CloudShareFolderLabel.isProviderList(nested.videos))
        precondition(CloudShareFolderLabel(quark.name).count == 2)
        precondition(CloudShareFolderLabel(baidu.name).provider == .baidu)
        precondition(CloudShareFolderLabel(unknown.name).count == 1 && CloudShareFolderLabel(unknown.name).provider == nil)
        precondition(CloudShareFolderLabel("百度的故事 (2026)").provider == nil)
        let leaf = Video(id: "opaque-resource", name: "Fixture resource", updatedAt: "2026-12-29")
        let direct = try await CatalogFolderResolution.page(quark, list: { id, page, filters in
            precondition(id == "opaque-quark" && page == 1 && filters.isEmpty)
            return CatalogPage(videos: [leaf], pageCount: 2)
        }, details: { _ in fatalError("Nonempty category must not fetch details") })
        precondition(direct.videos.first?.updatedAt == "2026-12-29" && direct.pageCount == 2)
        let page2 = try await CatalogFolderResolution.page(quark, page: 2, list: { _, page, _ in
            precondition(page == 2)
            return CatalogPage(videos: [])
        }, details: { _ in fatalError("Pagination must not fetch details") })
        precondition(page2.videos.isEmpty)
        let native = try await CatalogFolderResolution.page(quark, permitsDetailFallback: false, list: { _, _, _ in
            CatalogPage(videos: [])
        }, details: { _ in fatalError("Native file browser must not fetch details") })
        precondition(native.videos.isEmpty)
        precondition(CatalogFolderResolution.children([parent], of: parent).isEmpty)
        print("Cloud share adapter and nested folder tests passed")
    }
}
