import Foundation
import Testing
@testable import Swing_Music_Client

@MainActor
struct AuthFlowTests {
    // The web client's "Pair device" QR: "<server> <code>".
    @Test func thePairingQRIsServerAndCode() {
        let p = ServerConfigView.parseQRPayload("https://music.example.com 4f2a9c")
        #expect(p == QRAuthPayload(server: "https://music.example.com", token: nil, user: nil, pass: nil, code: "4f2a9c"))
    }

    @Test func jsonAndURLPayloadsAreAccepted() {
        let json = ServerConfigView.parseQRPayload(#"{"server":"http://10.0.0.2:1970","token":"abc"}"#)
        #expect(json?.server == "http://10.0.0.2:1970")
        #expect(json?.token == "abc")

        let url = ServerConfigView.parseQRPayload("swingmusic://pair?server=http://nas.local:1970&code=123456")
        #expect(url?.server == "http://nas.local:1970")
        #expect(url?.code == "123456")
    }

    @Test func randomTextIsNotAPairingCode() {
        #expect(ServerConfigView.parseQRPayload("hello world and more") == nil)
    }

    // A 401 that survives the token refresh posts .apiDidLoseAuthorization; the app goes back to login.
    @Test func losingTheSessionReturnsToLogin() async {
        let state = AppState()
        state.authed = true

        NotificationCenter.default.post(name: .apiDidLoseAuthorization, object: nil)
        // The observer hops to the main queue.
        for _ in 0..<50 where state.authed {
            try? await Task.sleep(for: .milliseconds(10))
        }

        #expect(!state.authed)
        #expect(state.authNotice != nil)
    }

    @Test func signingOutLeavesNoNotice() {
        let state = AppState()
        state.authed = true
        state.logout()
        #expect(!state.authed)
        #expect(state.authNotice == nil)
    }
}
