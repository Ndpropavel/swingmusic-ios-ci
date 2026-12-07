import Foundation
import Testing
@testable import Swing_Music_Client

// The pure parts of the network layer: error bodies, auth failures, URLs, address handling.
struct NetworkLayerTests {
    // MARK: Error bodies

    @Test func serverMessageReadsMsgOrError() {
        #expect(APIError.serverMessage(from: Data(#"{"msg":"User not found"}"#.utf8)) == "User not found")
        #expect(APIError.serverMessage(from: Data(#"{"error":"Playlist already exists"}"#.utf8)) == "Playlist already exists")
        #expect(APIError.serverMessage(from: Data(#"{"msg":"   "}"#.utf8)) == nil)
        #expect(APIError.serverMessage(from: Data("<html>".utf8)) == nil)
    }

    @Test func serverErrorPrefersTheServersOwnText() {
        #expect(APIError.server(409, message: "Playlist already exists").errorDescription == "Playlist already exists")
        #expect(APIError.server(500).errorDescription?.isEmpty == false)
    }

    // MARK: 401 / 422

    @Test func a401IsAlwaysAnAuthFailure() {
        #expect(APIError.isAuthFailure(status: 401, body: Data()))
    }

    // flask-jwt-extended: a token signed with another secret is a 422 with {"msg": "Signature verification failed"}.
    @Test func aJWT422IsAnAuthFailure() {
        let body = Data(#"{"msg":"Signature verification failed"}"#.utf8)
        #expect(APIError.isAuthFailure(status: 422, body: body))
    }

    // flask-openapi3 validation errors are 422 too, but a JSON array: not an auth problem.
    @Test func aValidation422IsNotAnAuthFailure() {
        let body = Data(#"[{"loc":["query","q"],"msg":"field required","type":"value_error.missing"}]"#.utf8)
        #expect(!APIError.isAuthFailure(status: 422, body: body))
        #expect(!APIError.isAuthFailure(status: 404, body: Data()))
    }

    @Test func networkErrorsReadAsHumanText() {
        let offline = APIError.network(URLError(.notConnectedToInternet)).errorDescription ?? ""
        let refused = APIError.network(URLError(.cannotConnectToHost)).errorDescription ?? ""
        #expect(!offline.isEmpty)
        #expect(!refused.isEmpty)
        #expect(offline != refused)
    }

    @Test func unauthorizedIsRecognised() {
        #expect(APIError.unauthorized.isUnauthorized)
        #expect(!APIError.server(401).isUnauthorized)
    }

    // MARK: Server address

    @Test func addressesGetASchemeAndLoseTrailingSlashes() {
        let api = API.shared
        #expect(api.normalizedServer(" 192.168.1.10:1970/ ") == "http://192.168.1.10:1970")
        #expect(api.normalizedServer("music.example.com") == "https://music.example.com")
        #expect(api.normalizedServer("http://nas.local:1970//") == "http://nas.local:1970")
    }

    @Test func bareHostsAreTriedOverBothSchemes() {
        let api = API.shared
        #expect(api.serverCandidates("music.example.com") == ["https://music.example.com", "http://music.example.com"])
        #expect(api.serverCandidates("https://music.example.com") == ["https://music.example.com"])
        #expect(api.serverCandidates("   ").isEmpty)
    }

    @Test func onboardingDataIsAServerProbe() throws {
        let json = #"{"onboardingComplete":true,"rootDirsSet":true,"adminExists":true,"scanMessage":"","fullScanInProgress":false}"#
        let probe = try JSONDecoder().decode(ServerProbe.self, from: Data(json.utf8))
        #expect(probe.onboardingComplete == true)
        #expect(probe.adminExists == true)
    }

    @Test func loginResponseCarriesTheRefreshToken() throws {
        let json = #"{"msg":"Logged in as admin","accesstoken":"a.b.c","refreshtoken":"r.s.t","maxage":2592000}"#
        let res = try JSONDecoder().decode(AuthResponse.self, from: Data(json.utf8))
        #expect(res.accesstoken == "a.b.c")
        #expect(res.refreshtoken == "r.s.t")
    }

    // MARK: URLs

    @Test func queryItemsAreSortedSoURLsAreStable() throws {
        let url = try API.shared.makeURL("/getall/albums", query: ["start": "0", "limit": "20", "sortby": "created_date"])
        #expect(url.query == "limit=20&sortby=created_date&start=0")
    }

    // /file/<hash> needs `filepath`; the Range-capable route comes first, /legacy last.
    @Test func streamURLsUseTheRangeRouteFirst() {
        let urls = API.shared.streamURLs("abc123", filepath: "/music/AC/DC & Co/01 + intro.flac", quality: "320")
        #expect(urls.count == 3)
        let first = urls[0].absoluteString
        #expect(first.hasSuffix("/file/abc123?filepath=%2Fmusic%2FAC%2FDC%20%26%20Co%2F01%20%2B%20intro.flac&quality=320"))
        #expect(urls[1].absoluteString.hasSuffix("quality=original"))
        #expect(urls[2].path.hasSuffix("/file/abc123/legacy"))
        #expect(!urls.contains { $0.path.hasPrefix("/stream/") || $0.path.hasPrefix("/track/") })
    }

    @Test func originalQualityHasNoDuplicateCandidate() {
        let urls = API.shared.streamURLs("abc123", filepath: "/m/a.mp3")
        #expect(urls.count == 2)
    }

    // The server only has /img/artist/<file>, /small/ and /medium/.
    @Test func artistImagesUseSizesTheServerHas() {
        #expect(API.shared.artistImg("a1.webp", size: "large")?.path.hasSuffix("/img/artist/a1.webp") == true)
        #expect(API.shared.artistImg("a1.webp", size: "small")?.path.hasSuffix("/img/artist/small/a1.webp") == true)
        #expect(API.shared.mixImg("m.webp", size: "large")?.path.hasSuffix("/img/mix/medium/m.webp") == true)
    }
}
