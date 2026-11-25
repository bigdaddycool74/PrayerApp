import Foundation
import SwiftUI
import UIKit

// MARK: - Quran Script / Font Presets (Matching Quran Majeed's 4 Options)

enum QuranScriptStyle: String, CaseIterable, Identifiable, Codable {
    case indopak = "indopak"
    case mushafTajweed = "mushaf_tajweed"
    case mushaf = "mushaf"
    case uthmanic = "uthmanic"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .indopak: return "Indopak"
        case .mushafTajweed: return "Mushaf Tajweed"
        case .mushaf: return "Mushaf"
        case .uthmanic: return "Uthmanic"
        }
    }

    var subtitle: String {
        switch self {
        case .indopak: return "Traditional Indo-Pak Quran font"
        case .mushafTajweed: return "Color-coded font for Tajweed"
        case .mushaf: return "Widely used Mushaf font"
        case .uthmanic: return "Uthmanic Arabic font"
        }
    }

    /// Exact PostScript font name bundled in `Resources/Fonts/` and registered via `UIAppFonts`.
    var postScriptFontName: String {
        switch self {
        case .indopak:
            return "AlQuran-IndoPak-by-QuranWBW"
        case .mushafTajweed, .mushaf:
            return "KFGQPCHAFSUthmanicScript-Regula"
        case .uthmanic:
            return "AmiriQuran-Regular"
        }
    }

    /// Tajweed color coding is supported only for Uthmanic-based scripts (not Indopak).
    var supportsTajweedToggle: Bool {
        self == .uthmanic
    }

    var alwaysUsesTajweedColors: Bool {
        self == .mushafTajweed
    }

    var usesIndoPakText: Bool {
        self == .indopak
    }

    /// Resolves a `UIFont` at the given point size, gracefully falling back to system Arabic if needed.
    func uiFont(size: CGFloat) -> UIFont {
        UIFont(name: postScriptFontName, size: size) ?? UIFont.systemFont(ofSize: size, weight: .regular)
    }

    /// Resolves a SwiftUI `Font` at the given point size.
    func swiftUIFont(size: CGFloat) -> Font {
        Font.custom(postScriptFontName, size: size)
    }
}

// MARK: - Reading Layout

enum QuranReadingLayout: String, CaseIterable, Identifiable, Codable {
    case mushafLines = "mushaf_lines"
    case verseCards = "verse_cards"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mushafLines: return "Mushaf Lines"
        case .verseCards: return "Verse Cards"
        }
    }

    var subtitle: String {
        switch self {
        case .mushafLines: return "Continuous flowing script with line separators"
        case .verseCards: return "Ayah-by-ayah cards with inline translation"
        }
    }
}

// MARK: - 5 High-Quality Quran Reciters (Mishary Default + 4 Curated)

enum QuranReciter: String, CaseIterable, Identifiable, Codable {
    case mishary = "mishary"
    case abdulbasit = "abdulbasit"
    case husary = "husary"
    case minshawi = "minshawi"
    case maher = "maher"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mishary: return "Mishary Rashid Al-Afasy"
        case .abdulbasit: return "Abdul Basit Abdus Samad"
        case .husary: return "Mahmoud Khalil Al-Husary"
        case .minshawi: return "Muhammad Siddiq Al-Minshawi"
        case .maher: return "Maher Al-Muaiqly"
        }
    }

    var originSubtitle: String {
        switch self {
        case .mishary: return "Kuwait • High-Quality Murattal"
        case .abdulbasit: return "Egypt • Classic Murattal"
        case .husary: return "Egypt • Teaching Murattal"
        case .minshawi: return "Egypt • Melodic Murattal"
        case .maher: return "Masjid al-Haram • Murattal"
        }
    }

    var shortName: String {
        switch self {
        case .mishary: return "Al-Afasy"
        case .abdulbasit: return "Abdul Basit"
        case .husary: return "Al-Husary"
        case .minshawi: return "Al-Minshawi"
        case .maher: return "Al-Muaiqly"
        }
    }

    /// Verified high-quality HTTPS MP3 URL for full surah playback & offline downloads.
    func audioURL(forSurah surahNumber: Int) -> URL {
        let clamped = max(1, min(114, surahNumber))
        let padded = String(format: "%03d", clamped)
        let urlString: String
        switch self {
        case .mishary:
            urlString = "https://download.quranicaudio.com/qdc/mishari_al_afasy/murattal/\(clamped).mp3"
        case .abdulbasit:
            urlString = "https://download.quranicaudio.com/qdc/abdul_baset/murattal/\(clamped).mp3"
        case .husary:
            urlString = "https://download.quranicaudio.com/qdc/khalil_al_husary/murattal/\(clamped).mp3"
        case .minshawi:
            urlString = "https://download.quranicaudio.com/qdc/siddiq_minshawi/murattal/\(clamped).mp3"
        case .maher:
            urlString = "https://server12.mp3quran.net/maher/\(padded).mp3"
        }
        return URL(string: urlString)!
    }
}

// MARK: - Bundled Offline Quran JSON Models

struct QuranDatasetPayload: Codable {
    let surahs: [QuranSurah]
}

struct QuranSurah: Codable, Identifiable, Hashable {
    let number: Int
    let arabicName: String
    let englishName: String
    let englishTranslation: String
    let revelationType: String
    let ayahs: [QuranAyah]

    var id: Int { number }
    var ayahCount: Int { ayahs.count }

    /// Standard Bismillah header shown before Surah 2...114 except Surah 9 (At-Tawbah).
    var showsBismillahHeader: Bool {
        number != 1 && number != 9
    }

    var firstPage: Int {
        ayahs.first?.page ?? 1
    }

    var firstJuz: Int {
        ayahs.first?.juz ?? 1
    }

    enum CodingKeys: String, CodingKey {
        case number = "n"
        case arabicName = "ar"
        case englishName = "en"
        case englishTranslation = "tr"
        case revelationType = "rev"
        case ayahs = "ayahs"
    }
}

struct QuranAyah: Codable, Identifiable, Hashable {
    let number: Int
    let uthmaniText: String
    let tajweedText: String
    let indopakText: String
    let englishText: String
    let juz: Int
    let page: Int
    let hizbQuarter: Int
    let isSajda: Bool

    var id: Int { number }

    enum CodingKeys: String, CodingKey {
        case number = "n"
        case uthmaniText = "u"
        case tajweedText = "t"
        case indopakText = "i"
        case englishText = "e"
        case juz = "j"
        case page = "p"
        case hizbQuarter = "h"
        case isSajda = "s"
    }
}

struct QuranJuzEntry: Identifiable, Hashable {
    let juzNumber: Int
    let startSurahNumber: Int
    let startAyahNumber: Int
    let startSurahEnglish: String
    let startSurahArabic: String
    let startPage: Int

    var id: Int { juzNumber }
}

// MARK: - Persistence Models (Auto-Resume & Custom Bookmarks)

struct QuranLastRead: Codable, Equatable {
    var surahNumber: Int
    var ayahNumber: Int
    var scrollFraction: Double
    var updatedAt: Date

    static let initial = QuranLastRead(
        surahNumber: 1,
        ayahNumber: 1,
        scrollFraction: 0.0,
        updatedAt: Date(timeIntervalSince1970: 0)
    )
}

struct QuranBookmark: Codable, Identifiable, Equatable {
    let id: UUID
    let surahNumber: Int
    let ayahNumber: Int
    var label: String
    let createdAt: Date

    init(
        id: UUID = UUID(),
        surahNumber: Int,
        ayahNumber: Int,
        label: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.surahNumber = surahNumber
        self.ayahNumber = ayahNumber
        self.label = label
        self.createdAt = createdAt
    }
}

// MARK: - Arabic Formatting & Tajweed Color Rules

enum QuranTextHelper {
    private static let arabicDigits = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]

    static func arabicNumerals(_ number: Int) -> String {
        String(number).map { char in
            if let d = char.wholeNumberValue, d >= 0, d < 10 {
                return arabicDigits[d]
            }
            return String(char)
        }.joined()
    }

    static func verseEndMarker(_ ayahNumber: Int) -> String {
        " \u{06DD}\(arabicNumerals(ayahNumber)) "
    }

    static let juzArabicTitles: [Int: String] = [
        1: "الجزء الأول", 2: "الجزء الثاني", 3: "الجزء الثالث", 4: "الجزء الرابع", 5: "الجزء الخامس",
        6: "الجزء السادس", 7: "الجزء السابع", 8: "الجزء الثامن", 9: "الجزء التاسع", 10: "الجزء العاشر",
        11: "الجزء الحادي عشر", 12: "الجزء الثاني عشر", 13: "الجزء الثالث عشر", 14: "الجزء الرابع عشر", 15: "الجزء الخامس عشر",
        16: "الجزء السادس عشر", 17: "الجزء السابع عشر", 18: "الجزء الثامن عشر", 19: "الجزء التاسع عشر", 20: "الجزء العشرون",
        21: "الجزء الحادي والعشرون", 22: "الجزء الثاني والعشرون", 23: "الجزء الثالث والعشرون", 24: "الجزء الرابع والعشرون", 25: "الجزء الخامس والعشرون",
        26: "الجزء السادس والعشرون", 27: "الجزء السابع والعشرون", 28: "الجزء الثامن والعشرون", 29: "الجزء التاسع والعشرون", 30: "الجزء الثلاثون"
    ]

    static func juzArabicTitle(for juz: Int) -> String {
        juzArabicTitles[juz] ?? "الجزء \(arabicNumerals(juz))"
    }

    /// Strips any leading UTF-8 BOM or Bismillah prefix that AlQuran.cloud includes inside Ayah 1 of Surahs 2...114.
    static func cleanedAyahText(
        _ rawText: String,
        surahNumber: Int,
        ayahNumber: Int,
        isTajweed: Bool
    ) -> String {
        let trimmed = rawText.replacingOccurrences(of: "\u{FEFF}", with: "")
        guard surahNumber != 1, surahNumber != 9, ayahNumber == 1 else {
            return trimmed
        }
        if isTajweed {
            let marker = "رَّح[p[ِي]مِ"
            if let range = trimmed.range(of: marker) {
                let remainder = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !remainder.isEmpty {
                    return remainder
                }
            }
        } else {
            let uthmaniPrefixes = [
                "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ ",
                "بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ ",
                "بِسۡمِ اللهِ الرَّحۡمٰنِ الرَّحِيۡمِ "
            ]
            for prefix in uthmaniPrefixes where trimmed.hasPrefix(prefix) {
                let stripped = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !stripped.isEmpty {
                    return stripped
                }
            }
        }
        return trimmed
    }
}

/// Legend & color palette for Tajweed rules parsed from AlQuran.cloud `[code[text]` markup.
enum TajweedRuleLegend: CaseIterable, Identifiable {
    case ghunnahIkhfa
    case qalqalah
    case maddNormal
    case maddPermissible
    case maddNecessary
    case silentLetter

    var id: String { title }

    var title: String {
        switch self {
        case .ghunnahIkhfa: return "Ghunnah / Ikhfa / Idgham"
        case .qalqalah: return "Qalqalah (Echo)"
        case .maddNormal: return "Madd Normal (2 counts)"
        case .maddPermissible: return "Madd Permissible / Obligatory (4–5)"
        case .maddNecessary: return "Madd Necessary (6 counts)"
        case .silentLetter: return "Silent / Hamzat Wasl / Lam Shamsiyah"
        }
    }

    var description: String {
        switch self {
        case .ghunnahIkhfa: return "Nasalization held for 2 beats (Idgham with Ghunnah, Ikhfa, Iqlab)"
        case .qalqalah: return "Bouncing / echoing sound on ق ط ب ج د when sakin"
        case .maddNormal: return "Natural 2-count elongation"
        case .maddPermissible: return "Extended 4–5 count elongation"
        case .maddNecessary: return "Longest mandatory 6-count elongation"
        case .silentLetter: return "Unpronounced connecting or silent letters"
        }
    }

    func uiColor(isDark: Bool) -> UIColor {
        switch self {
        case .ghunnahIkhfa:
            return isDark
                ? UIColor(red: 0.22, green: 0.84, blue: 0.58, alpha: 1) // #38D694
                : UIColor(red: 0.02, green: 0.58, blue: 0.38, alpha: 1)
        case .qalqalah:
            return isDark
                ? UIColor(red: 0.28, green: 0.72, blue: 0.96, alpha: 1) // #47B8F5
                : UIColor(red: 0.02, green: 0.48, blue: 0.76, alpha: 1)
        case .maddNormal:
            return isDark
                ? UIColor(red: 0.96, green: 0.72, blue: 0.26, alpha: 1) // #F5B842
                : UIColor(red: 0.78, green: 0.48, blue: 0.05, alpha: 1)
        case .maddPermissible:
            return isDark
                ? UIColor(red: 0.96, green: 0.48, blue: 0.22, alpha: 1) // #F57A38
                : UIColor(red: 0.85, green: 0.32, blue: 0.08, alpha: 1)
        case .maddNecessary:
            return isDark
                ? UIColor(red: 0.96, green: 0.30, blue: 0.42, alpha: 1) // #F54D6B
                : UIColor(red: 0.78, green: 0.12, blue: 0.24, alpha: 1)
        case .silentLetter:
            return isDark
                ? UIColor(red: 0.48, green: 0.54, blue: 0.62, alpha: 1) // #7A8A9E
                : UIColor(red: 0.46, green: 0.50, blue: 0.56, alpha: 1)
        }
    }

    func swiftUIColor(isDark: Bool) -> Color {
        Color(uiColor: uiColor(isDark: isDark))
    }

    static func category(for tagCode: Character) -> TajweedRuleLegend? {
        switch tagCode {
        case "g", "a", "f", "c", "i", "w":
            return .ghunnahIkhfa
        case "q":
            return .qalqalah
        case "n":
            return .maddNormal
        case "p", "o":
            return .maddPermissible
        case "m":
            return .maddNecessary
        case "h", "l", "s", "u", "d", "b":
            return .silentLetter
        default:
            return nil
        }
    }
}

/// Fast, zero-crash linear parser for AlQuran.cloud Tajweed bracket syntax (`[code[:id][text]`).
enum TajweedParser {
    /// Parses Tajweed-tagged text into an `NSAttributedString` for high-performance UIKit Mushaf rendering.
    static func nsAttributedString(
        from taggedText: String,
        font: UIFont,
        baseColor: UIColor,
        isDark: Bool
    ) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        let baseAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: baseColor
        ]

        let chars = Array(taggedText)
        let count = chars.count
        var i = 0
        var plainBuffer = ""

        func flushPlain() {
            if !plainBuffer.isEmpty {
                result.append(NSAttributedString(string: plainBuffer, attributes: baseAttrs))
                plainBuffer.removeAll(keepingCapacity: true)
            }
        }

        while i < count {
            if chars[i] == "[", i + 2 < count, chars[i + 1].isASCII, chars[i + 1].isLowercase {
                let code = chars[i + 1]
                var j = i + 2
                // Optional numeric ID like ":123"
                if j < count && chars[j] == ":" {
                    j += 1
                    while j < count && chars[j].isNumber {
                        j += 1
                    }
                }
                if j < count && chars[j] == "[" {
                    // Found valid opening `[code[:id][`, find matching `]`
                    let contentStart = j + 1
                    var k = contentStart
                    while k < count && chars[k] != "]" {
                        k += 1
                    }
                    if k < count {
                        flushPlain()
                        let segment = String(chars[contentStart..<k])
                        let color = TajweedRuleLegend.category(for: code)?.uiColor(isDark: isDark) ?? baseColor
                        result.append(
                            NSAttributedString(
                                string: segment,
                                attributes: [
                                    .font: font,
                                    .foregroundColor: color
                                ]
                            )
                        )
                        i = k + 1
                        continue
                    }
                }
            }
            plainBuffer.append(chars[i])
            i += 1
        }
        flushPlain()
        return result
    }

    /// Parses Tajweed-tagged text into a SwiftUI `AttributedString`.
    static func swiftUIAttributedString(
        from taggedText: String,
        font: UIFont,
        baseColor: UIColor,
        isDark: Bool
    ) -> AttributedString {
        let ns = nsAttributedString(from: taggedText, font: font, baseColor: baseColor, isDark: isDark)
        return (try? AttributedString(ns, including: \.uiKit)) ?? AttributedString(ns.string)
    }
}
