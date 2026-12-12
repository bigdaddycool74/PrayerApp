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

// MARK: - 4-Mode Translation & Transliteration Display

enum QuranTranslationDisplayMode: String, CaseIterable, Identifiable, Codable {
    case none = "none"
    case translationOnly = "translation_only"
    case transliterationOnly = "transliteration_only"
    case both = "both"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "None"
        case .translationOnly: return "Translation Only"
        case .transliterationOnly: return "Transliteration Only"
        case .both: return "Translation & Transliteration"
        }
    }

    var shortName: String {
        switch self {
        case .none: return "None"
        case .translationOnly: return "Translation"
        case .transliterationOnly: return "Transliteration"
        case .both: return "Both"
        }
    }

    var subtitle: String {
        switch self {
        case .none: return "Show Arabic Quran script only"
        case .translationOnly: return "English translation (Saheeh International)"
        case .transliterationOnly: return "English phonetic transliteration"
        case .both: return "Both transliteration & English translation"
        }
    }

    var showsTranslation: Bool {
        self == .translationOnly || self == .both
    }

    var showsTransliteration: Bool {
        self == .transliterationOnly || self == .both
    }

    var isEnabled: Bool {
        self != .none
    }
}

// MARK: - Tafsir Source Selection (Split-Pane Reader Commentary)

enum QuranTafsirSource: String, CaseIterable, Identifiable, Codable {
    case none = "none"
    case moyasar = "moyasar"
    case sahih = "sahih"
    case ibnKatheerArabic = "ibn_katheer_ar"
    case ibnKatheerEnglish = "ibn_katheer_en"
    case sadi = "sadi"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "Hide"
        case .moyasar: return "Al-Moyasar (Arabic)"
        case .sahih: return "Sahih International (English)"
        case .ibnKatheerArabic: return "Ibn Katheer (Arabic)"
        case .ibnKatheerEnglish: return "Ibn Katheer (English)"
        case .sadi: return "As-Sa'di (Arabic)"
        }
    }

    var shortName: String {
        switch self {
        case .none: return "Hide"
        case .moyasar: return "Al-Moyasar"
        case .sahih: return "Sahih"
        case .ibnKatheerArabic: return "Ibn Katheer (AR)"
        case .ibnKatheerEnglish: return "Ibn Katheer (EN)"
        case .sadi: return "As-Sa'di"
        }
    }

    /// Compact pill badge displayed on the right side of the draggable Tafsir divider.
    var badgeTitle: String {
        switch self {
        case .none: return ""
        case .moyasar: return "الميسر"
        case .sahih: return "Sahih"
        case .ibnKatheerArabic: return "ابن كثير"
        case .ibnKatheerEnglish: return "Ibn Katheer"
        case .sadi: return "السعدي"
        }
    }

    var subtitle: String {
        switch self {
        case .none: return "Hide the split-pane Tafsir panel while reading"
        case .moyasar: return "التفسير الميسر • Concise Arabic commentary (King Fahd Complex)"
        case .sahih: return "Clear English meaning in the split pane (100% offline)"
        case .ibnKatheerArabic: return "تفسير ابن كثير • Classic comprehensive Arabic tafsir"
        case .ibnKatheerEnglish: return "Abridged English Tafsir Ibn Katheer"
        case .sadi: return "تفسير السعدي • Clear modern Arabic commentary"
        }
    }

    var isRTL: Bool {
        switch self {
        case .moyasar, .ibnKatheerArabic, .sadi: return true
        case .none, .sahih, .ibnKatheerEnglish: return false
        }
    }

    /// Quran.com API v4 Tafsir ID (`nil` for `.none` and offline `.sahih`).
    var quranComTafsirId: Int? {
        switch self {
        case .none, .sahih: return nil
        case .moyasar: return 16
        case .ibnKatheerArabic: return 14
        case .ibnKatheerEnglish: return 169
        case .sadi: return 91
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

    /// Quran.com QDC API v4 reciter ID for exact millisecond ayah-level audio synchronization.
    var qdcReciterId: Int? {
        switch self {
        case .mishary: return 7
        case .abdulbasit: return 2
        case .husary: return 6
        case .minshawi: return 9
        case .maher: return nil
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

/// Millisecond-accurate start/end timestamp for a single ayah inside a full-surah recitation MP3.
struct QuranAyahTiming: Codable, Equatable {
    let ayah: Int
    let startSeconds: Double
    let endSeconds: Double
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
    let transliterationText: String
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
        case transliterationText = "l"
        case juz = "j"
        case page = "p"
        case hizbQuarter = "h"
        case isSajda = "s"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        number = try c.decode(Int.self, forKey: .number)
        uthmaniText = try c.decode(String.self, forKey: .uthmaniText)
        tajweedText = try c.decode(String.self, forKey: .tajweedText)
        indopakText = try c.decode(String.self, forKey: .indopakText)
        englishText = try c.decode(String.self, forKey: .englishText)
        transliterationText = try c.decodeIfPresent(String.self, forKey: .transliterationText) ?? ""
        juz = try c.decode(Int.self, forKey: .juz)
        page = try c.decode(Int.self, forKey: .page)
        hizbQuarter = try c.decode(Int.self, forKey: .hizbQuarter)
        isSajda = try c.decode(Bool.self, forKey: .isSajda)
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

struct QuranWirdProgress: Codable, Equatable {
    var dailyPageGoal: Int
    var pagesReadByDay: [String: Int]
    var visitedPagesByDay: [String: [Int]]
    var khatmahPagesCompleted: Int
    var updatedAt: Date

    static let initial = QuranWirdProgress(
        dailyPageGoal: 4,
        pagesReadByDay: [:],
        visitedPagesByDay: [:],
        khatmahPagesCompleted: 0,
        updatedAt: Date(timeIntervalSince1970: 0)
    )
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

    /// Thread-safe cache for crisp Retina circle badges with Arabic-Indic ayah numerals centered inside,
    /// matching Quran Majeed across all 4 fonts (Indopak, Mushaf Tajweed, Mushaf, Uthmanic).
    private static let badgeCacheLock = NSLock()
    private static var badgeImageCache: [String: UIImage] = [:]

    static func ayahCircleAttachment(
        ayahNumber: Int,
        arabicFont: UIFont,
        strokeColor: UIColor,
        textColor: UIColor,
        screenScale: CGFloat = 3.0
    ) -> NSAttributedString {
        let diameter = max(24.0, min(46.0, round(arabicFont.pointSize * 1.0)))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        strokeColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let colorKey = "\(Int(r * 255))_\(Int(g * 255))_\(Int(b * 255))"
        let cacheKey = "\(ayahNumber)_\(Int(diameter))_\(colorKey)"

        badgeCacheLock.lock()
        let cachedImage = badgeImageCache[cacheKey]
        badgeCacheLock.unlock()

        let image: UIImage
        if let cachedImage {
            image = cachedImage
        } else {
            let size = CGSize(width: diameter + 4, height: diameter + 2)
            let format = UIGraphicsImageRendererFormat()
            format.scale = screenScale
            format.opaque = false
            let renderer = UIGraphicsImageRenderer(size: size, format: format)
            let rendered = renderer.image { ctx in
                let lineWidth = max(1.15, diameter * 0.048)
                let circleRect = CGRect(
                    x: 2 + lineWidth / 2,
                    y: 1 + lineWidth / 2,
                    width: diameter - lineWidth,
                    height: diameter - lineWidth
                )
                ctx.cgContext.setStrokeColor(strokeColor.cgColor)
                ctx.cgContext.setLineWidth(lineWidth)
                ctx.cgContext.strokeEllipse(in: circleRect)

                let numeral = arabicNumerals(ayahNumber)
                let digitCount = numeral.count
                let numScale: CGFloat = digitCount >= 3 ? 0.36 : (digitCount == 2 ? 0.44 : 0.50)
                let numFont = UIFont.systemFont(ofSize: max(10, diameter * numScale), weight: .semibold)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: numFont,
                    .foregroundColor: textColor
                ]
                let textSize = (numeral as NSString).size(withAttributes: attrs)
                let textRect = CGRect(
                    x: circleRect.midX - textSize.width / 2,
                    y: circleRect.midY - textSize.height / 2,
                    width: textSize.width,
                    height: textSize.height
                )
                (numeral as NSString).draw(in: textRect, withAttributes: attrs)
            }
            badgeCacheLock.lock()
            if badgeImageCache.count > 500 {
                badgeImageCache.removeAll(keepingCapacity: true)
            }
            badgeImageCache[cacheKey] = rendered
            badgeCacheLock.unlock()
            image = rendered
        }

        let attachment = NSTextAttachment()
        attachment.image = image
        let yOffset = (arabicFont.capHeight - image.size.height) / 2.0 - diameter * 0.06
        attachment.bounds = CGRect(x: 0, y: yOffset, width: image.size.width, height: image.size.height)

        let combined = NSMutableAttributedString(string: " ")
        combined.append(NSAttributedString(attachment: attachment))
        combined.append(NSAttributedString(string: " "))
        return combined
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

    /// Strips BOM, zero-width artifacts, inline Rub-el-Hizb symbols, font-incompatible diacritics,
    /// IndoPak trailing waqf marks (which otherwise float over the ayah circle badge), and Bismillah prefix on Ayah 1.
    static func cleanedAyahText(
        _ rawText: String,
        surahNumber: Int,
        ayahNumber: Int,
        isTajweed: Bool,
        scriptStyle: QuranScriptStyle = .mushafTajweed
    ) -> String {
        var text = rawText
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{200F}", with: "")
            .replacingOccurrences(of: "\u{06DE}", with: "") // Remove inline Rub-el-Hizb symbol (shown in header bar)
            .replacingOccurrences(of: "\u{0672}", with: "\u{0670}") // Wavy alef -> standard Uthmanic dagger alef

        // KFGQPCUthmanicHafs.ttf draws U+06DF/U+06E0 as white solid dots inside dashed circles;
        // normalize to U+0652 which the Hafs font renders as the authentic small circular sukun.
        if scriptStyle == .mushaf || scriptStyle == .mushafTajweed {
            text = text
                .replacingOccurrences(of: "\u{06DF}", with: "\u{0652}")
                .replacingOccurrences(of: "\u{06E0}", with: "\u{0652}")
        }

        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip trailing ayah-end waqf/ruku marks in IndoPak (U+0615 small high tah,
        // U+06D6...U+06DC pause signs, U+06E9 sajdah, U+E000...U+E0FF IndoPak PUA glyphs,
        // and isolated trailing iqlab marks) so no characters ever float over ayah circles.
        if scriptStyle == .indopak {
            text = text
                .replacingOccurrences(of: "\u{2002}", with: " ")
                .replacingOccurrences(of: "\u{2003}", with: " ")
            var scalars = Array(text.unicodeScalars)
            while let last = scalars.last {
                let v = last.value
                let isSpaceOrFormat = (v == 0x0020 || v == 0x00A0 || (v >= 0x2000 && v <= 0x200F) || v == 0xFEFF || v == 0x000A || v == 0x000D || v == 0x0009)
                let isWaqfOrEndMark = (v == 0x0615)
                    || (v >= 0x06D6 && v <= 0x06DC)
                    || (v == 0x06E9)
                    || (v >= 0xE000 && v <= 0xE0FF)
                let isIsolatedTrailingMeem: Bool = {
                    guard v == 0x06E2 || v == 0x06ED else { return false }
                    guard scalars.count >= 2 else { return true }
                    let prev = scalars[scalars.count - 2].value
                    return prev == 0x0020 || prev == 0x00A0 || (prev >= 0x2000 && prev <= 0x200F)
                }()
                if isSpaceOrFormat || isWaqfOrEndMark || isIsolatedTrailingMeem {
                    scalars.removeLast()
                } else {
                    break
                }
            }
            text = String(String.UnicodeScalarView(scalars))
        }

        guard surahNumber != 1, surahNumber != 9, ayahNumber == 1 else {
            return text
        }
        if isTajweed {
            let marker = "رَّح[p[ِي]مِ"
            if let range = text.range(of: marker) {
                let remainder = text[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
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
            for prefix in uthmaniPrefixes where text.hasPrefix(prefix) {
                let stripped = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !stripped.isEmpty {
                    return stripped
                }
            }
        }
        return text
    }

    /// Converts Quran.com v4 HTML tafsir payloads into clean, readable plain paragraphs.
    static func plainTafsirText(from rawHTML: String) -> String {
        var text = rawHTML
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "</(p|div|h1|h2|h3|h4|h5|h6|li)>", with: "\n\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)

        let entities: [(String, String)] = [
            ("&nbsp;", " "),
            ("&amp;", "&"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&rsquo;", "’"),
            ("&lsquo;", "‘"),
            ("&rdquo;", "”"),
            ("&ldquo;", "“"),
            ("&mdash;", "—"),
            ("&ndash;", "–"),
            ("&hellip;", "…")
        ]
        for (entity, replacement) in entities {
            if text.contains(entity) {
                text = text.replacingOccurrences(of: entity, with: replacement)
            }
        }

        // Collapse excessive spaces per line while preserving paragraph breaks
        let paragraphs = text
            .components(separatedBy: .newlines)
            .map { $0.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }

        var cleaned: [String] = []
        var lastWasEmpty = true
        for line in paragraphs {
            if line.isEmpty {
                if !lastWasEmpty {
                    cleaned.append("")
                    lastWasEmpty = true
                }
            } else {
                cleaned.append(line)
                lastWasEmpty = false
            }
        }
        return cleaned.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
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

/// Fast, zero-leak Unicode-scalar stack parser for AlQuran.cloud Tajweed bracket syntax (`[code[:id][text]`).
/// Builds ONE unbroken Arabic string and applies foreground color attributes by UTF-16 range,
/// extending combining-mark starts backward to their base letter so CoreText never draws dotted circles (`◌`)
/// or breaks Arabic cursive shaping.
enum TajweedParser {
    private static let darkColorByAscii: [UInt8: UIColor] = {
        var map: [UInt8: UIColor] = [:]
        for ascii in UInt8(97)...UInt8(122) {
            if let cat = TajweedRuleLegend.category(for: Character(Unicode.Scalar(ascii))) {
                map[ascii] = cat.uiColor(isDark: true)
            }
        }
        return map
    }()

    private static let lightColorByAscii: [UInt8: UIColor] = {
        var map: [UInt8: UIColor] = [:]
        for ascii in UInt8(97)...UInt8(122) {
            if let cat = TajweedRuleLegend.category(for: Character(Unicode.Scalar(ascii))) {
                map[ascii] = cat.uiColor(isDark: false)
            }
        }
        return map
    }()

    private static func isArabicCombiningScalar(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        return (v >= 0x064B && v <= 0x065F)
            || v == 0x0670
            || (v >= 0x06D6 && v <= 0x06ED)
            || (v >= 0x0610 && v <= 0x061A)
    }

    /// Ultra-fast single-pass tag stripper for plain monochrome Mushaf (KFGQPC Madinah Mushaf),
    /// giving identical Lam-Alif ligatures and orthography as Mushaf Tajweed without color runs.
    static func plainText(from taggedText: String) -> String {
        let scalars = Array(taggedText.unicodeScalars)
        let count = scalars.count
        var out = ""
        out.unicodeScalars.reserveCapacity(count)

        var i = 0
        while i < count {
            let sc = scalars[i]
            if sc == "[", i + 2 < count {
                let nextVal = scalars[i + 1].value
                if nextVal >= 97 && nextVal <= 122 {
                    var j = i + 2
                    if j < count && scalars[j] == ":" {
                        j += 1
                        while j < count && scalars[j].value >= 48 && scalars[j].value <= 57 {
                            j += 1
                        }
                    }
                    if j < count && scalars[j] == "[" {
                        i = j + 1
                        continue
                    }
                }
            }
            if sc == "]" || sc == "[" || sc == "\u{06DE}" {
                i += 1
                continue
            }
            if sc == "\u{0672}" {
                out.unicodeScalars.append("\u{0670}")
            } else if sc == "\u{06DF}" || sc == "\u{06E0}" {
                out.unicodeScalars.append("\u{0652}")
            } else {
                out.unicodeScalars.append(sc)
            }
            i += 1
        }
        return out
    }

    /// Parses Tajweed-tagged text and appends directly into `target` in one allocation-minimal pass.
    static func appendParsed(
        from taggedText: String,
        font: UIFont,
        baseColor: UIColor,
        isDark: Bool,
        paragraphStyle: NSParagraphStyle? = nil,
        to target: NSMutableAttributedString
    ) {
        let scalars = Array(taggedText.unicodeScalars)
        let count = scalars.count

        var plainScalars: [Unicode.Scalar] = []
        plainScalars.reserveCapacity(count)

        var colorCodePerScalar: [UInt8] = []
        colorCodePerScalar.reserveCapacity(count)

        var codeStack: [UInt8] = []
        var i = 0

        while i < count {
            let sc = scalars[i]
            if sc == "[", i + 2 < count {
                let nextVal = scalars[i + 1].value
                if nextVal >= 97 && nextVal <= 122 { // ASCII 'a'...'z'
                    var j = i + 2
                    if j < count && scalars[j] == ":" {
                        j += 1
                        while j < count && scalars[j].value >= 48 && scalars[j].value <= 57 {
                            j += 1
                        }
                    }
                    if j < count && scalars[j] == "[" {
                        codeStack.append(UInt8(nextVal))
                        i = j + 1
                        continue
                    }
                }
            }

            if sc == "]" {
                if !codeStack.isEmpty {
                    codeStack.removeLast()
                }
                i += 1
                continue
            }

            if sc == "[" || sc == "\u{06DE}" {
                i += 1
                continue
            }

            let normalizedScalar: Unicode.Scalar
            if sc == "\u{0672}" {
                normalizedScalar = "\u{0670}"
            } else if sc == "\u{06DF}" || sc == "\u{06E0}" {
                normalizedScalar = "\u{0652}"
            } else {
                normalizedScalar = sc
            }

            plainScalars.append(normalizedScalar)
            colorCodePerScalar.append(codeStack.last ?? 0)
            i += 1
        }

        let outCount = plainScalars.count
        if outCount > 1 {
            for idx in 1..<outCount {
                let code = colorCodePerScalar[idx]
                if code != 0 && colorCodePerScalar[idx - 1] == 0 && isArabicCombiningScalar(plainScalars[idx]) {
                    var back = idx - 1
                    while back > 0 && isArabicCombiningScalar(plainScalars[back]) {
                        colorCodePerScalar[back] = code
                        back -= 1
                    }
                    colorCodePerScalar[back] = code
                }
            }
        }

        var plainString = ""
        plainString.unicodeScalars.reserveCapacity(outCount)
        var utf16Offsets = [Int](repeating: 0, count: outCount + 1)
        var utf16Pos = 0
        for idx in 0..<outCount {
            let s = plainScalars[idx]
            utf16Offsets[idx] = utf16Pos
            plainString.unicodeScalars.append(s)
            utf16Pos += s.utf16.count
        }
        utf16Offsets[outCount] = utf16Pos

        let baseOffset = target.length
        var baseAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: baseColor
        ]
        if let paragraphStyle {
            baseAttrs[.paragraphStyle] = paragraphStyle
        }
        target.append(NSAttributedString(string: plainString, attributes: baseAttrs))

        let colorMap = isDark ? darkColorByAscii : lightColorByAscii
        var idx = 0
        while idx < outCount {
            let code = colorCodePerScalar[idx]
            if code == 0 {
                idx += 1
                continue
            }
            var end = idx + 1
            while end < outCount && colorCodePerScalar[end] == code {
                end += 1
            }
            if let color = colorMap[code] {
                let startU16 = baseOffset + utf16Offsets[idx]
                let lenU16 = utf16Offsets[end] - utf16Offsets[idx]
                if lenU16 > 0 {
                    target.addAttribute(.foregroundColor, value: color, range: NSRange(location: startU16, length: lenU16))
                }
            }
            idx = end
        }
    }

    /// Parses Tajweed-tagged text into a single contiguous `NSMutableAttributedString`.
    static func nsAttributedString(
        from taggedText: String,
        font: UIFont,
        baseColor: UIColor,
        isDark: Bool
    ) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        result.beginEditing()
        appendParsed(from: taggedText, font: font, baseColor: baseColor, isDark: isDark, to: result)
        result.endEditing()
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
