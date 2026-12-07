import Foundation
import Testing
@testable import Swing_Music_Client

struct LocalizationTests {
    // API is a class of the app module, so this is the app bundle, not the test bundle.
    private func table(_ lang: String) -> [String: String]? {
        guard let path = Bundle(for: API.self).path(forResource: "Localizable", ofType: "strings",
                                                               inDirectory: nil, forLocalization: lang) else { return nil }
        return NSDictionary(contentsOfFile: path) as? [String: String]
    }

    @Test func russianCoversEveryKeyedString() throws {
        let en = try #require(table("en"))
        let ru = try #require(table("ru"))
        let missing = en.keys.filter { ru[$0] == nil }.sorted()
        #expect(missing.isEmpty, "missing in ru: \(missing)")
    }

    // A translation must keep the placeholders of the English text, or String(format:) misreads arguments.
    @Test func placeholdersMatch() throws {
        let en = try #require(table("en"))
        let ru = try #require(table("ru"))
        func specs(_ s: String) -> [String] {
            let re = NSRegularExpression.safe(pattern: "%(lld|@|d|f)")
            return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { (s as NSString).substring(with: $0.range) }.sorted()
        }
        for (key, value) in en {
            #expect(specs(value) == specs(ru[key] ?? ""), "\(key)")
        }
    }
}
