import Foundation
import Testing

/// Checks the translations in Resources/<lang>.lproj against each other and against the
/// texts used in the sources, so a new string or a broken file is caught here.
@Suite struct LocalizationTests {
    static let languages: Set<String> = ["en", "it", "fr", "de", "es", "pt-PT", "nl", "pl", "sv", "da", "nb", "fi", "cs", "el", "uk"]
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let resources = root.appendingPathComponent("Resources")

    private func table(_ language: String, _ name: String) throws -> [String: String] {
        let url = Self.resources.appendingPathComponent("\(language).lproj/\(name).strings")
        let data = try Data(contentsOf: url)
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String],
                            "\(language)/\(name).strings is not a valid strings file")
    }

    /// The format specifiers of a string, in order (%@, %lld…).
    private func specifiers(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(?:@|lld|ld|d)")
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .map { String(text[Range($0.range, in: text)!]) }
    }

    @Test func everyLanguageIsShipped() throws {
        let folders = try FileManager.default.contentsOfDirectory(atPath: Self.resources.path)
            .filter { $0.hasSuffix(".lproj") }
            .map { String($0.dropLast(".lproj".count)) }
        #expect(Set(folders) == Self.languages)
    }

    @Test func englishMapsKeysToThemselves() throws {
        let english = try table("en", "Localizable")
        #expect(!english.isEmpty)
        for (key, value) in english { #expect(key == value) }
    }

    @Test func everyLanguageHasEveryKeyWithTheSameSpecifiers() throws {
        let keys = Set(try table("en", "Localizable").keys)
        for language in Self.languages.sorted() {
            let strings = try table(language, "Localizable")
            #expect(Set(strings.keys) == keys, "\(language): keys differ from English")
            for (key, value) in strings {
                #expect(!value.isEmpty, "\(language): empty translation for \(key)")
                #expect(specifiers(value) == specifiers(key), "\(language): specifiers differ in \(key)")
            }
        }
    }

    @Test func infoPlistTextsAreTranslated() throws {
        let plist = try #require(NSDictionary(contentsOf: Self.resources.appendingPathComponent("Info.plist")) as? [String: Any])
        let usageKeys = plist.keys.filter { $0.hasSuffix("UsageDescription") }
        let typeNames = (plist["CFBundleDocumentTypes"] as? [[String: Any]] ?? []).compactMap { $0["CFBundleTypeName"] as? String }
        let expected = Set(usageKeys + typeNames)
        #expect(expected.count == 7)
        for language in Self.languages.sorted() {
            #expect(Set(try table(language, "InfoPlist").keys) == expected, "\(language): InfoPlist.strings keys")
        }
        #expect(plist["CFBundleDevelopmentRegion"] as? String == "en")
        #expect(Set(plist["CFBundleLocalizations"] as? [String] ?? []) == Self.languages)
    }

    /// Every `loc("…")` and SwiftUI text literal in the sources has an English entry.
    @Test func everySourceTextHasAnEntry() throws {
        let placeholder = "\u{1}"
        let english = Set(try table("en", "Localizable").keys.map {
            $0.replacingOccurrences(of: "%(?:@|lld|ld|d)", with: placeholder, options: .regularExpression)
        })
        let sources = Self.root.appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        var found = 0
        for file in files {
            let code = try String(contentsOf: file, encoding: .utf8)
            for literal in Self.localizedLiterals(in: code, placeholder: placeholder) {
                found += 1
                #expect(english.contains(literal), "\(file.lastPathComponent): no translation entry for \"\(literal)\"")
            }
        }
        #expect(found > 60)
    }

    /// The string literals passed to `loc(`, `Text(`, `Toggle(`, `Label(` and `.help(`, with each
    /// interpolation `\(…)` replaced by `placeholder`.
    static func localizedLiterals(in code: String, placeholder: String) -> [String] {
        let starts = ["loc(\"", "Text(\"", "Toggle(\"", "Label(\"", ".help(\""]
        var result: [String] = []
        let chars = Array(code)
        var i = 0
        while i < chars.count {
            guard let start = starts.first(where: { matches(chars, at: i, $0) }) else { i += 1; continue }
            i += start.count
            var literal = ""
            while i < chars.count, chars[i] != "\"" {
                if chars[i] == "\\", i + 1 < chars.count, chars[i + 1] == "(" {
                    var depth = 0
                    i += 1
                    repeat {
                        if chars[i] == "(" { depth += 1 } else if chars[i] == ")" { depth -= 1 }
                        i += 1
                    } while depth > 0 && i < chars.count
                    literal += placeholder
                } else if chars[i] == "\\", i + 1 < chars.count {
                    literal.append(chars[i + 1])
                    i += 2
                } else {
                    literal.append(chars[i])
                    i += 1
                }
            }
            result.append(literal)
            i += 1
        }
        return result
    }

    private static func matches(_ chars: [Character], at index: Int, _ text: String) -> Bool {
        let pattern = Array(text)
        guard index + pattern.count <= chars.count else { return false }
        return Array(chars[index..<index + pattern.count]) == pattern
    }
}
