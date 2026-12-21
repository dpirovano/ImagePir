import Foundation

/// A release number such as `1.0.3` (or the tag `v1.0.3`), compared number by number.
struct AppVersion: Comparable, Sendable, CustomStringConvertible {
    /// The text without the leading "v", as used in the release file names.
    let description: String
    /// Without trailing zeros, so 1.1 equals 1.1.0.
    private let numbers: [Int]

    init?(_ text: String) {
        let text = text.hasPrefix("v") ? String(text.dropFirst()) : text
        var numbers: [Int] = []
        for part in text.split(separator: ".", omittingEmptySubsequences: false) {
            // Int() alone would also accept a sign.
            guard part.utf8.allSatisfy({ (48...57).contains($0) }), let number = Int(part) else { return nil }
            numbers.append(number)
        }
        while numbers.last == 0 { numbers.removeLast() }
        self.numbers = numbers
        description = text
    }

    /// The version of the running app; nil outside the app bundle (`swift run`, tests).
    static var current: AppVersion? {
        guard Bundle.main.bundleIdentifier == "io.github.dpirovano.ImagePir",
              let text = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        else { return nil }
        return AppVersion(text)
    }

    static func == (a: AppVersion, b: AppVersion) -> Bool { a.numbers == b.numbers }
    static func < (a: AppVersion, b: AppVersion) -> Bool { a.numbers.lexicographicallyPrecedes(b.numbers) }
}
