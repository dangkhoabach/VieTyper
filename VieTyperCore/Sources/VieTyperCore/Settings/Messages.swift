/// The messages the app and the input method send each other. They carry one word and never
/// anything that was typed.
public enum Messages {
    /// From the input method: Vietnamese was turned on or off. The object is `vietnamese` or `english`.
    public static let languageChanged = "com.dangkhoabach.vietyper.language-changed"
    /// To the input method. The object is `vietnamese`, `english`, `toggle` or `report`.
    public static let setLanguage = "com.dangkhoabach.vietyper.set-language"
    /// To the input method: the settings file was written again.
    public static let settingsChanged = "com.dangkhoabach.vietyper.settings-changed"
    /// To the input method: forget which applications could not be edited in place, and try
    /// them again.
    public static let forgetApplications = "com.dangkhoabach.vietyper.forget-applications"

    public static let vietnamese = "vietnamese"
    public static let english = "english"
    public static let toggle = "toggle"
    public static let report = "report"
}
