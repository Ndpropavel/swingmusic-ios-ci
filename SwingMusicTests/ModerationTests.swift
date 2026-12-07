import Testing
import Foundation
@testable import Swing_Music_Client

/// Complaint/ban-appeal models and request bodies (server: src/swingmusic/api/moderation.py).
struct ModerationTests {
    @Test func decodesComplaintWithSnakeCaseKeys() throws {
        let json = """
        {"id":7,"reporter":"bob","target_type":"user","target_id":"alice","reason":"spam",
         "details":"posts links","status":"open","created_at":1700000000,
         "updated_at":0,"resolution":"","resolved_by":""}
        """
        let c = try JSONDecoder().decode(Complaint.self, from: Data(json.utf8))
        #expect(c.id == 7)
        #expect(c.targetType == .user)
        #expect(c.targetID == "alice")
        #expect(c.status == .open)
        #expect(c.isPending)
        #expect(!c.isAppeal)
    }

    @Test func appealComplaintIsDetected() throws {
        let json = """
        {"id":8,"reporter":"","target_type":"user","target_id":"alice","reason":"appeal",
         "details":"it was a mistake","status":"appeal","created_at":1}
        """
        let c = try JSONDecoder().decode(Complaint.self, from: Data(json.utf8))
        #expect(c.isAppeal)
        #expect(c.isPending)
    }

    @Test func unknownFieldsDoNotBreakDecoding() throws {
        let json = #"{"id":9,"status":"resolved","target_type":"track","extra":1}"#
        let c = try JSONDecoder().decode(Complaint.self, from: Data(json.utf8))
        #expect(c.id == 9)
        #expect(c.status == .resolved)
        #expect(!c.isPending)
    }

    @Test func appealBodyUsesEmailWhenLoginLooksLikeOne() {
        let b = BanAppeal.body(for: .init(login: "Bob@Example.com ", reason: " sorry "))
        #expect(b["email"] == "bob@example.com")
        #expect(b["username"] == nil)
        #expect(b["reason"] == "sorry")
    }

    @Test func appealBodyUsesUsernameOtherwise() {
        let b = BanAppeal.body(for: .init(login: " bob ", reason: "sorry"))
        #expect(b["username"] == "bob")
        #expect(b["email"] == nil)
    }

    @Test func appealValidation() {
        #expect(BanAppeal.validate(.init(login: "", reason: "x")) != nil)
        #expect(BanAppeal.validate(.init(login: "bob", reason: " ")) != nil)
        #expect(BanAppeal.validate(.init(login: "bob", reason: String(repeating: "a", count: 2001))) != nil)
        #expect(BanAppeal.validate(.init(login: "bob", reason: "please")) == nil)
    }

    @Test func bannedLoginErrorCarriesServerReason() {
        let err = APIError.banned("Banned until 2026-02-01 for spam")
        #expect(err.errorDescription == "Banned until 2026-02-01 for spam")
        let plain = APIError.banned(nil)
        #expect(plain.errorDescription?.isEmpty == false)
    }

    @Test func banStatusProblemMapsToBanned() {
        let body = Data(#"{"msg":"You are banned","error":"banned"}"#.utf8)
        guard case .banned(let msg) = AccountAuth.problem(status: 403, data: body) else {
            Issue.record("expected .banned")
            return
        }
        #expect(msg == "You are banned")
    }

    @Test func banEntryTerm() throws {
        let json = #"[{"username":"bob","reason":"spam","until":null,"by":"admin"},{"username":"eve","reason":"x","until":1700000000,"by":"admin"}]"#
        let entries = try JSONDecoder().decode([Moderation.BanEntry].self, from: Data(json.utf8))
        #expect(entries.count == 2)
        #expect(entries[0].isPermanent)
        #expect(!entries[1].isPermanent)
    }

    @Test func resolveActionsMatchServerVocabulary() {
        #expect(Moderation.ResolveAction.allCases.map(\.rawValue) == ["ban", "unban", "reject", "dismiss"])
    }
}
