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

    // E-mail accounts: the same rules as the server (api/account.py).
    @Test func emailAddressesAreCheckedLikeTheServer() {
        #expect(AccountAuth.isValidEmail(" me@example.com "))
        for bad in ["", "me", "me@", "@x.io", "a b@x.io", "a@x", String(repeating: "a", count: 250) + "@x.io"] {
            #expect(!AccountAuth.isValidEmail(bad), "\(bad)")
        }
    }

    @Test func registrationFormIsValidatedBeforeSending() {
        func check(_ email: String = "me@x.io", _ pass: String = "longenough", _ confirm: String = "longenough", _ user: String = "") -> AccountAuth.Problem? {
            AccountAuth.validateRegistration(email: email, password: pass, confirm: confirm, username: user)
        }
        #expect(check() == nil)
        #expect(check("admin") == .invalidEmail)
        #expect(check("me@x.io", "short", "short") == .weakPassword)
        #expect(check("me@x.io", "longenough", "different") == .passwordMismatch)
        #expect(check("me@x.io", "longenough", "longenough", " Guest ") == .reservedUsername)
    }

    @Test func serverErrorCodesBecomeMessages() {
        func problem(_ status: Int, _ json: String) -> AccountAuth.Problem {
            AccountAuth.problem(status: status, data: Data(json.utf8))
        }
        #expect(problem(409, #"{"error":"email_taken","msg":"E-mail already registered"}"#) == .emailTaken)
        #expect(problem(409, #"{"error":"username_taken"}"#) == .usernameTaken)
        #expect(problem(403, #"{"error":"registration_closed"}"#) == .registrationClosed)
        #expect(problem(401, #"{"error":"invalid_credentials"}"#) == .invalidCredentials)
        #expect(problem(429, #"{"error":"throttled"}"#) == .throttled)
        #expect(problem(400, #"{"error":"something_new","msg":"Nope"}"#) == .other("Nope"))
        // A server without /api/auth/*: its JWT guard answers 401 without an error code, or the route is unknown.
        #expect(problem(401, #"{"msg":"Missing cookie \"access_token_cookie\""}"#) == .unsupported)
        #expect(problem(404, "<html></html>") == .unsupported)
        #expect(problem(405, "") == .unsupported)
        #expect(problem(500, "") == .other(nil))
        #expect(!AccountAuth.Problem.other(nil).message.isEmpty)
    }

    @Test func signingOutLeavesNoNotice() {
        let state = AppState()
        state.authed = true
        state.logout()
        #expect(!state.authed)
        #expect(state.authNotice == nil)
    }
}
