import Foundation
import SwiftUI

/// Offline Quran data loader, reading settings manager, auto-resume tracker, and bookmark store.
/// Persists Last Read and Bookmarks to both `UserDefaults` and `NSUbiquitousKeyValueStore` so
/// progress survives sideloaded app updates.
@MainActor
final class QuranManager: ObservableObject {
    // MARK: - Dataset State

    @Published private(set) var surahs: [QuranSurah] = []
    @Published private(set) var juzEntries: [QuranJuzEntry] = []
    @Published private(set) var isLoaded: Bool = false

    // MARK: - Reading & Display Preferences

    @Published var scriptStyle: QuranScriptStyle {
        didSet {
            UserDefaults.standard.set(scriptStyle.rawValue, forKey: Keys.scriptStyle)
        }
    }

    /// Optional Tajweed color toggle when `.uthmanic` script is selected (always ON for `.mushafTajweed`, OFF for `.indopak` / `.mushaf`).
    @Published var uthmanicTajweedEnabled: Bool {
        didSet {
            UserDefaults.standard.set(uthmanicTajweedEnabled, forKey: Keys.uthmanicTajweed)
        }
    }

    @Published var readingLayout: QuranReadingLayout {
        didSet {
            UserDefaults.standard.set(readingLayout.rawValue, forKey: Keys.readingLayout)
        }
    }

    /// Arabic Quran font size in points (20...48).
    @Published var fontSize: Double {
        didSet {
            UserDefaults.standard.set(fontSize, forKey: Keys.fontSize)
        }
    }

    @Published var showTranslation: Bool {
        didSet {
            UserDefaults.standard.set(showTranslation, forKey: Keys.showTranslation)
        }
    }

    @Published var showLineSeparators: Bool {
        didSet {
            UserDefaults.standard.set(showLineSeparators, forKey: Keys.showLineSeparators)
        }
    }

    @Published var showPageNumbers: Bool {
        didSet {
            UserDefaults.standard.set(showPageNumbers, forKey: Keys.showPageNumbers)
        }
    }

    @Published var showHizbInfo: Bool {
        didSet {
            UserDefaults.standard.set(showHizbInfo, forKey: Keys.showHizbInfo)
        }
    }

    @Published var disableStandbyWhileReading: Bool {
        didSet {
            UserDefaults.standard.set(disableStandbyWhileReading, forKey: Keys.disableStandby)
        }
    }

    /// Default auto-scroll pace in minutes per Juz (e.g., 30 min/juz; lower = faster).
    @Published var minutesPerJuz: Double {
        didSet {
            UserDefaults.standard.set(minutesPerJuz, forKey: Keys.minutesPerJuz)
        }
    }

    // MARK: - Progress & Bookmarks

    @Published private(set) var lastRead: QuranLastRead = .initial
    @Published private(set) var bookmarks: [QuranBookmark] = []

    /// Whether Tajweed colors should currently be rendered given the active script preset.
    var isTajweedActive: Bool {
        switch scriptStyle {
        case .mushafTajweed:
            return true
        case .uthmanic:
            return uthmanicTajweedEnabled
        case .indopak, .mushaf:
            return false
        }
    }

    // MARK: - Storage Keys

    private enum Keys {
        static let scriptStyle = "quran_script_style_v1"
        static let uthmanicTajweed = "quran_uthmanic_tajweed_v1"
        static let readingLayout = "quran_reading_layout_v1"
        static let fontSize = "quran_font_size_v1"
        static let showTranslation = "quran_show_translation_v1"
        static let showLineSeparators = "quran_show_line_separators_v1"
        static let showPageNumbers = "quran_show_page_numbers_v1"
        static let showHizbInfo = "quran_show_hizb_info_v1"
        static let disableStandby = "quran_disable_standby_v1"
        static let minutesPerJuz = "quran_minutes_per_juz_v1"
        static let lastRead = "quran_last_read_v1"
        static let bookmarks = "quran_bookmarks_v1"
    }

    // MARK: - Initialization

    init() {
        let defaults = UserDefaults.standard

        let savedStyle = defaults.string(forKey: Keys.scriptStyle) ?? QuranScriptStyle.mushafTajweed.rawValue
        self.scriptStyle = QuranScriptStyle(rawValue: savedStyle) ?? .mushafTajweed

        self.uthmanicTajweedEnabled = defaults.object(forKey: Keys.uthmanicTajweed) as? Bool ?? false

        let savedLayout = defaults.string(forKey: Keys.readingLayout) ?? QuranReadingLayout.mushafLines.rawValue
        self.readingLayout = QuranReadingLayout(rawValue: savedLayout) ?? .mushafLines

        let savedSize = defaults.double(forKey: Keys.fontSize)
        self.fontSize = savedSize >= 20 ? min(48, savedSize) : 32.0

        self.showTranslation = defaults.object(forKey: Keys.showTranslation) as? Bool ?? false
        self.showLineSeparators = defaults.object(forKey: Keys.showLineSeparators) as? Bool ?? true
        self.showPageNumbers = defaults.object(forKey: Keys.showPageNumbers) as? Bool ?? true
        self.showHizbInfo = defaults.object(forKey: Keys.showHizbInfo) as? Bool ?? true
        self.disableStandbyWhileReading = defaults.object(forKey: Keys.disableStandby) as? Bool ?? true

        let savedPace = defaults.double(forKey: Keys.minutesPerJuz)
        self.minutesPerJuz = savedPace >= 5 ? min(120, savedPace) : 30.0

        loadProgressAndBookmarks()
        loadBundledQuranAsync()
    }

    // MARK: - Bundled Offline JSON Loading

    private func loadBundledQuranAsync() {
        Task.detached(priority: .userInitiated) {
            guard let url = Bundle.main.url(forResource: "quran_data", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let payload = try? JSONDecoder().decode(QuranDatasetPayload.self, from: data) else {
                await MainActor.run {
                    self.isLoaded = true
                }
                return
            }

            let builtJuz = Self.computeJuzEntries(from: payload.surahs)

            await MainActor.run {
                self.surahs = payload.surahs
                self.juzEntries = builtJuz
                self.isLoaded = true
            }
        }
    }

    nonisolated private static func computeJuzEntries(from surahs: [QuranSurah]) -> [QuranJuzEntry] {
        var seen = Set<Int>()
        var result: [QuranJuzEntry] = []
        result.reserveCapacity(30)

        for surah in surahs {
            for ayah in surah.ayahs {
                if !seen.contains(ayah.juz) {
                    seen.insert(ayah.juz)
                    result.append(
                        QuranJuzEntry(
                            juzNumber: ayah.juz,
                            startSurahNumber: surah.number,
                            startAyahNumber: ayah.number,
                            startSurahEnglish: surah.englishName,
                            startSurahArabic: surah.arabicName,
                            startPage: ayah.page
                        )
                    )
                    if seen.count == 30 {
                        return result.sorted { $0.juzNumber < $1.juzNumber }
                    }
                }
            }
        }
        return result.sorted { $0.juzNumber < $1.juzNumber }
    }

    // MARK: - Lookup Helpers

    func surah(number: Int) -> QuranSurah? {
        guard number >= 1, number <= surahs.count else {
            return surahs.first { $0.number == number }
        }
        let candidate = surahs[number - 1]
        return candidate.number == number ? candidate : surahs.first { $0.number == number }
    }

    func ayah(surahNumber: Int, ayahNumber: Int) -> QuranAyah? {
        guard let s = surah(number: surahNumber) else { return nil }
        if ayahNumber >= 1, ayahNumber <= s.ayahs.count {
            return s.ayahs[ayahNumber - 1]
        }
        return s.ayahs.first { $0.number == ayahNumber }
    }

    /// Returns the display text for an ayah based on active script style.
    func displayText(for ayah: QuranAyah, in surahNumber: Int) -> String {
        if scriptStyle.usesIndoPakText {
            return QuranTextHelper.cleanedAyahText(
                ayah.indopakText,
                surahNumber: surahNumber,
                ayahNumber: ayah.number,
                isTajweed: false,
                scriptStyle: scriptStyle
            )
        }
        if isTajweedActive {
            return QuranTextHelper.cleanedAyahText(
                ayah.tajweedText,
                surahNumber: surahNumber,
                ayahNumber: ayah.number,
                isTajweed: true,
                scriptStyle: scriptStyle
            )
        }
        // Plain Mushaf uses KFGQPCUthmanicHafs.ttf with tag-stripped Madinah Mushaf text
        // so all Lam-Alif ligatures (e.g. وَبِٱلْأَخِرَةِ) render identically to Mushaf Tajweed.
        if scriptStyle == .mushaf {
            let cleaned = QuranTextHelper.cleanedAyahText(
                ayah.tajweedText,
                surahNumber: surahNumber,
                ayahNumber: ayah.number,
                isTajweed: true,
                scriptStyle: .mushaf
            )
            return TajweedParser.plainText(from: cleaned)
        }
        return QuranTextHelper.cleanedAyahText(
            ayah.uthmaniText,
            surahNumber: surahNumber,
            ayahNumber: ayah.number,
            isTajweed: false,
            scriptStyle: scriptStyle
        )
    }

    // MARK: - Auto-Resume ("Last Read")

    func updateLastRead(surahNumber: Int, ayahNumber: Int, scrollFraction: Double = 0) {
        let clampedScroll = min(1.0, max(0.0, scrollFraction))
        let updated = QuranLastRead(
            surahNumber: surahNumber,
            ayahNumber: max(1, ayahNumber),
            scrollFraction: clampedScroll,
            updatedAt: Date()
        )
        lastRead = updated
        persistLastRead(updated)
    }

    // MARK: - Bookmarks

    func isBookmarked(surahNumber: Int, ayahNumber: Int) -> Bool {
        bookmarks.contains { $0.surahNumber == surahNumber && $0.ayahNumber == ayahNumber }
    }

    func toggleBookmark(surahNumber: Int, ayahNumber: Int, label: String = "") {
        if let idx = bookmarks.firstIndex(where: { $0.surahNumber == surahNumber && $0.ayahNumber == ayahNumber }) {
            bookmarks.remove(at: idx)
        } else {
            let newItem = QuranBookmark(
                surahNumber: surahNumber,
                ayahNumber: ayahNumber,
                label: label
            )
            bookmarks.insert(newItem, at: 0)
        }
        persistBookmarks()
    }

    func addBookmark(surahNumber: Int, ayahNumber: Int, label: String) {
        if let idx = bookmarks.firstIndex(where: { $0.surahNumber == surahNumber && $0.ayahNumber == ayahNumber }) {
            bookmarks[idx].label = label
        } else {
            let newItem = QuranBookmark(
                surahNumber: surahNumber,
                ayahNumber: ayahNumber,
                label: label
            )
            bookmarks.insert(newItem, at: 0)
        }
        persistBookmarks()
    }

    func removeBookmark(id: UUID) {
        bookmarks.removeAll { $0.id == id }
        persistBookmarks()
    }

    // MARK: - Local + iCloud KVS Persistence

    private let jsonEncoder = JSONEncoder()
    private let jsonDecoder = JSONDecoder()

    private func loadProgressAndBookmarks() {
        let defaults = UserDefaults.standard
        let kvStore = NSUbiquitousKeyValueStore.default
        _ = kvStore.synchronize()

        // Last Read: pick freshest between local UserDefaults and iCloud KVS
        var lastReadCandidates: [QuranLastRead] = []
        if let localData = defaults.data(forKey: Keys.lastRead),
           let decoded = try? jsonDecoder.decode(QuranLastRead.self, from: localData) {
            lastReadCandidates.append(decoded)
        }
        if let cloudData = kvStore.data(forKey: Keys.lastRead),
           let decoded = try? jsonDecoder.decode(QuranLastRead.self, from: cloudData) {
            lastReadCandidates.append(decoded)
        }
        if let freshest = lastReadCandidates.max(by: { $0.updatedAt < $1.updatedAt }) {
            self.lastRead = freshest
        }

        // Bookmarks
        if let localData = defaults.data(forKey: Keys.bookmarks),
           let decoded = try? jsonDecoder.decode([QuranBookmark].self, from: localData) {
            self.bookmarks = decoded
        } else if let cloudData = kvStore.data(forKey: Keys.bookmarks),
                  let decoded = try? jsonDecoder.decode([QuranBookmark].self, from: cloudData) {
            self.bookmarks = decoded
        }
    }

    private func persistLastRead(_ value: QuranLastRead) {
        guard let data = try? jsonEncoder.encode(value) else { return }
        UserDefaults.standard.set(data, forKey: Keys.lastRead)
        NSUbiquitousKeyValueStore.default.set(data, forKey: Keys.lastRead)
    }

    private func persistBookmarks() {
        guard let data = try? jsonEncoder.encode(bookmarks) else { return }
        UserDefaults.standard.set(data, forKey: Keys.bookmarks)
        NSUbiquitousKeyValueStore.default.set(data, forKey: Keys.bookmarks)
    }
}
