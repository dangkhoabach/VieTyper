import Foundation

/// The in-app language, independent of System Settings › Language & Region. Views use
/// `LocalizedStringKey` everywhere, so overriding `\.locale` on the root views is enough to make
/// the switch take effect.
enum AppLocale: String, CaseIterable, Identifiable {
    case en, vi

    static let key = "languagePreference"

    var id: Self { self }

    var locale: Locale { Locale(identifier: rawValue) }

    /// Falls back to the system's language exactly once, on first launch, before the user has
    /// picked anything in Settings.
    static var systemDefault: AppLocale {
        Locale.current.language.languageCode?.identifier == "vi" ? .vi : .en
    }

    /// The language picked in Settings.
    static var selected: AppLocale {
        UserDefaults.standard.string(forKey: key).flatMap(AppLocale.init(rawValue:)) ?? systemDefault
    }

    /// The `.lproj` bundle of the in-app language, for `String(localized:bundle:)`.
    /// `String(localized:)` alone reads the system language and ignores the `\.locale` override
    /// the views get, so anything built as a `String` (menu titles, messages, validation) goes
    /// through this. A key the table doesn't have comes back as itself, the English text.
    static var bundle: Bundle {
        Bundle.main.path(forResource: selected.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }
}
