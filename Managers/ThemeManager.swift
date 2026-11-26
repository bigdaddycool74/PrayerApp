import SwiftUI

/// Controls Day Mode, Night Mode, or Auto (System/Solar) appearance.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case day = "Day Mode"
    case night = "Night Mode"
    case auto = "Auto"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .day: return "sun.max.fill"
        case .night: return "moon.stars.fill"
        case .auto: return "circle.lefthalf.filled"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .day: return .light
        case .night: return .dark
        case .auto: return nil
        }
    }
}

/// FastDi-inspired accent color themes.
enum AccentTheme: String, CaseIterable, Identifiable {
    case emerald = "Emerald"
    case gold = "Desert Gold"
    case ocean = "Ocean Blue"
    case amethyst = "Amethyst"
    case coral = "Sunset Coral"

    var id: String { rawValue }

    var primaryColor: Color {
        switch self {
        case .emerald: return Color(red: 0.36, green: 0.84, blue: 0.65)   // #5CD6A6
        case .gold: return Color(red: 0.90, green: 0.72, blue: 0.29)      // #E5B84B
        case .ocean: return Color(red: 0.22, green: 0.74, blue: 0.97)     // #38BDF8
        case .amethyst: return Color(red: 0.65, green: 0.55, blue: 0.98)  // #A78BFA
        case .coral: return Color(red: 0.98, green: 0.44, blue: 0.52)     // #FB7185
        }
    }
}

/// Centralized theme, appearance, and version manager.
@MainActor
final class ThemeManager: ObservableObject {
    /// Semantic incremental version number.
    static let appVersion: String = {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.32"
    }()

    static let buildNumber: String = {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "32"
    }()

    @AppStorage("appearanceMode") var appearanceModeRaw: String = AppearanceMode.night.rawValue {
        didSet {
            objectWillChange.send()
            SharedPrayerStore.update { $0.appearanceModeRawValue = self.appearanceModeRaw }
        }
    }

    @AppStorage("accentTheme") var accentThemeRaw: String = AccentTheme.emerald.rawValue {
        didSet {
            objectWillChange.send()
            SharedPrayerStore.update { $0.accentThemeRawValue = self.accentThemeRaw }
        }
    }

    init() {
        let mode = appearanceModeRaw
        let accent = accentThemeRaw
        SharedPrayerStore.update({
            $0.appearanceModeRawValue = mode
            $0.accentThemeRawValue = accent
        }, reloadWidgets: false)
    }

    var appearanceMode: AppearanceMode {
        get { AppearanceMode(rawValue: appearanceModeRaw) ?? .night }
        set { appearanceModeRaw = newValue.rawValue }
    }

    var accentTheme: AccentTheme {
        get { AccentTheme(rawValue: accentThemeRaw) ?? .emerald }
        set { accentThemeRaw = newValue.rawValue }
    }

    var accentColor: Color {
        accentTheme.primaryColor
    }

    /// Resolves whether the current view should render dark surfaces given the system environment.
    func isDark(systemScheme: ColorScheme) -> Bool {
        switch appearanceMode {
        case .day: return false
        case .night: return true
        case .auto: return systemScheme == .dark
        }
    }

    // MARK: - Adaptive Surfaces

    func backgroundColor(systemScheme: ColorScheme) -> Color {
        isDark(systemScheme: systemScheme)
            ? Color(red: 0.035, green: 0.043, blue: 0.055)
            : Color(red: 0.95, green: 0.96, blue: 0.97)
    }

    func cardSurfaceColor(systemScheme: ColorScheme) -> Color {
        isDark(systemScheme: systemScheme)
            ? Color(red: 0.075, green: 0.090, blue: 0.114)
            : Color.white
    }

    func primaryTextColor(systemScheme: ColorScheme) -> Color {
        isDark(systemScheme: systemScheme)
            ? Color.white
            : Color(red: 0.07, green: 0.09, blue: 0.12)
    }

    func secondaryTextColor(systemScheme: ColorScheme) -> Color {
        isDark(systemScheme: systemScheme)
            ? Color.white.opacity(0.6)
            : Color(red: 0.35, green: 0.40, blue: 0.47)
    }

    func subtleBorderColor(systemScheme: ColorScheme) -> Color {
        isDark(systemScheme: systemScheme)
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.08)
    }
}
