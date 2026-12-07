import Foundation

/// Text in the user's language. Keys are the English text, so a language or a string
/// without a translation shows English. Translations live in `Resources/<lang>.lproj/`,
/// copied into the app by `scripts/make-app.sh`; string literals given to SwiftUI views
/// (Text, Toggle, Label, help) use the same files on their own.
func loc(_ key: String.LocalizationValue) -> String {
    String(localized: key)
}
