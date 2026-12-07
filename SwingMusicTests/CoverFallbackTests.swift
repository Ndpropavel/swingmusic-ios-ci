import Foundation
import Testing
@testable import Swing_Music_Client

// X-Cover-Fallback: 1 marks the server's stand-in image for an album without a cover.
@Suite(.serialized)
struct CoverFallbackTests {
    private func response(_ headers: [String: String]) -> URLResponse {
        HTTPURLResponse(url: URL(string: "http://server/img/thumbnail/medium/a.webp")!,
                        statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!
    }

    @Test func theFallbackHeaderIsRecognised() {
        #expect(CoverFallback.isFallback(response(["X-Cover-Fallback": "1", "Content-Type": "image/webp"])))
        #expect(CoverFallback.isFallback(response(["x-cover-fallback": "1"])))
        #expect(!CoverFallback.isFallback(response(["Content-Type": "image/webp"])))
        #expect(!CoverFallback.isFallback(response(["X-Cover-Fallback": "0"])))
    }

    @Test func aMissingCoverIsNotAskedForAgainForAWhile() {
        CoverFallback.forgetAll()
        let url = URL(string: "http://server/img/thumbnail/medium/nocover.webp")!
        let t0 = Date(timeIntervalSince1970: 1_000_000)

        #expect(!CoverFallback.isKnownMissing(url, now: t0))
        CoverFallback.markMissing(url, now: t0)
        #expect(CoverFallback.isKnownMissing(url, now: t0.addingTimeInterval(60)))
        #expect(!CoverFallback.isKnownMissing(url, now: t0.addingTimeInterval(CoverFallback.retryAfter + 1)))
    }
}
