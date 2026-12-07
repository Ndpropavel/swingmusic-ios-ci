import Foundation

extension NSRegularExpression {
    /// For patterns written in the source. A bad pattern is a programming error, but it shouldn't
    /// crash the app: it logs and yields a regex that never matches.
    static func safe(pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            assertionFailure("Invalid regex \(pattern): \(error)")
            Log.error("regex", "Invalid pattern \(pattern): \(error.localizedDescription)")
            return neverMatching
        }
    }

    private static let neverMatching: NSRegularExpression = {
        // "(?!)" always compiles; the fallback keeps the type non-optional without try!.
        (try? NSRegularExpression(pattern: "(?!)")) ?? NSRegularExpression()
    }()
}
