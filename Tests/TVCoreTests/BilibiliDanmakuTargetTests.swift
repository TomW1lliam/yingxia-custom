import Foundation
import Testing
@testable import TVCore

@Test func onlyABilibiliVideosPageTakesComments() {
    #expect(BilibiliDanmakuTarget(page: URL(string: "https://www.bilibili.com/bangumi/play/ep779775")!, offset: 0) != nil)
    #expect(BilibiliDanmakuTarget(page: URL(string: "https://www.bilibili.com/video/BV1xx411c7mD?p=1")!, offset: 0) != nil)
    for other in ["https://www.bilibili.com/read/cv1", "https://www.iqiyi.com/v_pmh8cpkrtg.html", "https://example.com/video/BV1xx411c7mD"] {
        #expect(BilibiliDanmakuTarget(page: URL(string: other)!, offset: 0) == nil)
    }
}

@Test func aCommentGoesToTheEpisodeOnThePage() async throws {
    let season = #"{"code":0,"result":{"episodes":[{"id":1,"aid":10,"cid":100},{"id":2,"aid":20,"cid":200}]}}"#
    let view = #"{"code":0,"data":{"aid":30,"cid":300}}"#
    let http = DanmakuHTTP { Data(($0.url!.path.contains("season") ? season : view).utf8) }
    let episode = try #require(BilibiliDanmakuTarget(page: URL(string: "https://www.bilibili.com/bangumi/play/ep2")!, offset: 0))
    #expect(try #require(try await episode.video(http: http)) == (20, 200))
    let video = try #require(BilibiliDanmakuTarget(page: URL(string: "https://www.bilibili.com/video/BV1xx411c7mD")!, offset: 0))
    #expect(try #require(try await video.video(http: http)) == (30, 300))
    // An episode the list doesn't have is no one else's.
    let gone = try #require(BilibiliDanmakuTarget(page: URL(string: "https://www.bilibili.com/bangumi/play/ep3")!, offset: 0))
    #expect(try await gone.video(http: http) == nil)
}

@Test func externalPublishingIsDisabled() {
    #expect(BilibiliDanmakuTarget.sender == nil)
}

/// Results kept by an earlier version have no page.
@Test func danmakuKeptBeforeStillReads() throws {
    let kept = #"{"comments":[],"track":"t","source":"s","cached":false,"state":"loaded"}"#
    #expect(try JSONDecoder().decode(AutomaticDanmakuResult.self, from: Data(kept.utf8)).page == nil)
}
