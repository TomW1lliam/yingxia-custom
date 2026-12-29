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
    var isFolder: Bool { category == "folder" }
}

@main enum CloudShareCatalogStandaloneTests {
    static func main() {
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
        print("Cloud share adapter tests passed")
    }
}
