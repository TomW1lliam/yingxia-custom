import Foundation

@main
enum CloudShareStandaloneTests {
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError(message) }
    }
    static func item(_ id: String, _ url: String, _ updated: String? = nil) -> CloudShareResource? {
        CloudShareResource(id: id, title: "Test " + id, shareURL: url, updated: updated)
    }

    static func main() {
        let quark = "https://pan.quark.cn/s/demo-"
        let uc = "https://drive.uc.cn/s/demo-"
        let a = item("source-1", quark + "1", "2026-12-05")
        let b = item("source-2", quark + "2", "2026-12-25 09:30:00")
        let c = item("source-3", uc + "1")
        let d = item("source-4", quark + "3", "not a date")
        let duplicate = item("source-2-duplicate", quark + "2", "2026-12-26")
        let revised = CloudShareResults.groups([a, b, c, d, duplicate])
        require(revised?.map(\.provider) == [.quark, .uc], "provider grouping")
        require(revised?.map { $0.resources.count } == [3, 1], "deduplicate exact share address")
        require(revised?.first?.resources.map(\.id) == ["source-2-duplicate", "source-1", "source-4"], "newest and nil-last")
        require(revised?.last?.resources.first?.updated == nil, "unknown date is not fabricated")
        require(revised?.first?.resources.last?.updated == nil, "invalid date is not fabricated")
        require(revised?.first?.resources.first?.updated?.display == "2026-12-26", "show reported date")
        require(CloudShareResults.groups([a, nil]) == nil, "ordinary mixed catalog answer must stay on the normal route")
        require(CloudShareResults.groups([a]) == nil, "single result must stay normal")
        require(CloudShareResults.groups([a, a]) == nil, "duplicates alone are not multi-resource")
        require(CloudShareResults.groups([a, item("source-1", quark + "different")]) == nil, "ambiguous opaque id must not resolve wrong resource")
        require(CloudShareResults.groups([item("x", quark + "1?pwd=one"), item("y", quark + "1?pwd=two")])?.first?.resources.count == 2, "do not strip access parameters")
        require(CloudShareProvider.recognize("https://pan.quark.cn.example.invalid/s/demo") == nil, "reject lookalike host")
        require(CloudShareProvider.recognize("https://pan.quark.cn@evil.example/s/demo") == nil, "reject userinfo trick")
        require(CloudShareProvider.recognize("https://pan.quark.cn/my/files") == nil, "ordinary drive page is not a share")
        require(CloudShareProvider.recognize("https://pan.quark.cn/s/") == nil, "missing share id")
        require(CloudShareProvider.recognize("https://www.alipan.com/s/demo") == .aliyun, "Aliyun alias")
        require(CloudShareProvider.recognize("https://pan.baidu.com/s/demo") == .baidu, "Baidu")
        require(CloudShareProvider.recognize("https://115.com/s/demo") == .pan115, "115")
        require(CloudShareProvider.recognize("https://www.123pan.com/s/demo") == .pan123, "123")
        require(CloudShareProvider.recognize("https://cloud.189.cn/t/demo") == .tianyi, "Tianyi")
        require(CloudShareProvider.recognize("https://pan.xunlei.com/s/demo") == .xunlei, "Xunlei")
        require(CloudShareTimestamp("2026-02-30") == nil, "reject invalid date")
        require(CloudShareTimestamp("2026-12-29T10:30:00+08:00")?.sortDate == CloudShareTimestamp("2026-12-29T02:30:00Z")?.sortDate, "respect explicit zone")
        require(CloudShareTimestamp("1767225600")?.sortDate == CloudShareTimestamp("1767225600000")?.sortDate, "Unix seconds/milliseconds")
        require(CloudShareTimestamp("1767225600")?.display.hasSuffix("UTC") == true, "display explicit UTC for Unix timestamp")
        let ties = CloudShareResults.groups([item("first", quark + "x", "2026-12-29"), item("second", quark + "y", "2026-12-29")])
        require(ties?.first?.resources.map(\.id) == ["first", "second"], "stable ties")
        print("Cloud share grouping checks passed")
    }
}
