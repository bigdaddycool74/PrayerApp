import Foundation

/// Curated classic Athan reciters bundled inside `Resources/`.
enum AthanReciter: String, CaseIterable, Identifiable, Codable {
    case mishary = "mishary"
    case makkah = "makkah"
    case madinah = "madinah"
    case alaqsa = "alaqsa"
    case abdulbasit = "abdulbasit"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mishary:
            return "Mishary Rashid Al-Afasy"
        case .makkah:
            return "Makkah (Masjid al-Haram)"
        case .madinah:
            return "Madinah (Al-Masjid an-Nabawi)"
        case .alaqsa:
            return "Al-Aqsa Mosque (Jerusalem)"
        case .abdulbasit:
            return "Abdul Basit Abdus Samad"
        }
    }

    var originSubtitle: String {
        switch self {
        case .mishary:
            return "Kuwait"
        case .makkah:
            return "Sheikh Ali Ahmed Mulla • Mecca"
        case .madinah:
            return "Prophet's Mosque • Medina"
        case .alaqsa:
            return "Al-Quds • Jerusalem"
        case .abdulbasit:
            return "Cairo • Egypt"
        }
    }

    /// Bundled 29-second 16-bit Linear PCM `.caf` filename for `UNNotificationSound`.
    var cafFilename: String {
        "\(rawValue)_adhan.caf"
    }

    /// Base resource name without extension for `Bundle.main.url(forResource:withExtension:)`.
    var resourceBaseName: String {
        "\(rawValue)_adhan"
    }
}
