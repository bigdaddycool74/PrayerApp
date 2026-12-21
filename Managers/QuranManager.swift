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

    /// 4-way translation & transliteration display mode (None / Translation / Transliteration / Both).
    @Published var translationDisplayMode: QuranTranslationDisplayMode {
        didSet {
            UserDefaults.standard.set(translationDisplayMode.rawValue, forKey: Keys.translationDisplayMode)
            UserDefaults.standard.set(translationDisplayMode.showsTranslation, forKey: Keys.showTranslation)
        }
    }

    /// Text size in points for English translation & transliteration (12...28).
    @Published var translationFontSize: Double {
        didSet {
            UserDefaults.standard.set(translationFontSize, forKey: Keys.translationFontSize)
        }
    }

    /// Active Tafsir commentary displayed in the draggable bottom split pane (`.none` = Hide).
    @Published var selectedTafsir: QuranTafsirSource {
        didSet {
            UserDefaults.standard.set(selectedTafsir.rawValue, forKey: Keys.selectedTafsir)
        }
    }

    /// Text size in points for the split-pane Tafsir viewer (14...34).
    @Published var tafsirFontSize: Double {
        didSet {
            UserDefaults.standard.set(tafsirFontSize, forKey: Keys.tafsirFontSize)
        }
    }

    /// Remembered height ratio of the resizable bottom Tafsir panel (0.18...0.72).
    @Published var tafsirPanelFraction: Double {
        didSet {
            UserDefaults.standard.set(tafsirPanelFraction, forKey: Keys.tafsirPanelFraction)
        }
    }

    var showTranslation: Bool {
        translationDisplayMode.showsTranslation
    }

    var showTransliteration: Bool {
        translationDisplayMode.showsTransliteration
    }

    // MARK: - Disk-Cached On-Demand Tafsir State

    @Published private(set) var tafsirTextCache: [String: String] = [:]
    @Published private(set) var loadingTafsirKeys: Set<String> = []
    @Published private(set) var tafsirErrorMessage: String?
    private var loadedSurahTafsirKeys: Set<String> = []
    private var inFlightTafsirTasks: [String: Task<Void, Never>] = [:]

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
    @Published private(set) var wirdProgress: QuranWirdProgress = .initial
    /// One-shot deep-link trigger (e.g., tapping Surah Al-Kahf Friday shortcut from PrayerView).
    @Published var pendingSurahToOpen: Int? = nil

    /// Daily page goal (1...30, default 4 pages/day).
    var dailyPageGoal: Int {
        get { wirdProgress.dailyPageGoal }
        set {
            let clamped = max(1, min(30, newValue))
            guard wirdProgress.dailyPageGoal != clamped else { return }
            wirdProgress.dailyPageGoal = clamped
            wirdProgress.updatedAt = Date()
            persistWirdProgress(wirdProgress)
        }
    }

    var pagesReadToday: Int {
        wirdProgress.pagesReadByDay[Self.wirdDateKey(for: Date())] ?? 0
    }

    var dailyWirdFraction: Double {
        min(1.0, Double(pagesReadToday) / Double(max(1, dailyPageGoal)))
    }

    var readingStreakDays: Int {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.startOfDay(for: Date())
        var streak = 0
        var cursor = today

        // If the user hasn't read yet today, still display their active streak from yesterday
        let todayCount = wirdProgress.pagesReadByDay[Self.wirdDateKey(for: today)] ?? 0
        if todayCount == 0 {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: today) else { return 0 }
            cursor = yesterday
        }

        while true {
            let key = Self.wirdDateKey(for: cursor)
            if (wirdProgress.pagesReadByDay[key] ?? 0) > 0 {
                streak += 1
                guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
            } else {
                break
            }
        }
        return streak
    }

    static let totalMushafPages: Int = 604

    var khatmahPagesCompleted: Int {
        min(Self.totalMushafPages, max(0, wirdProgress.khatmahPagesCompleted))
    }

    var khatmahFraction: Double {
        Double(khatmahPagesCompleted) / Double(Self.totalMushafPages)
    }

    var khatmahPercent: Int {
        Int((khatmahFraction * 100.0).rounded())
    }

    var khatmahJuzCompleted: Int {
        guard khatmahPagesCompleted > 0 else { return 0 }
        return min(30, max(1, Int(ceil(Double(khatmahPagesCompleted) / (Double(Self.totalMushafPages) / 30.0)))))
    }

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
        static let translationDisplayMode = "quran_translation_mode_v2"
        static let translationFontSize = "quran_translation_font_size_v1"
        static let selectedTafsir = "quran_selected_tafsir_v1"
        static let tafsirFontSize = "quran_tafsir_font_size_v1"
        static let tafsirPanelFraction = "quran_tafsir_panel_fraction_v1"
        static let showLineSeparators = "quran_show_line_separators_v1"
        static let showPageNumbers = "quran_show_page_numbers_v1"
        static let showHizbInfo = "quran_show_hizb_info_v1"
        static let disableStandby = "quran_disable_standby_v1"
        static let minutesPerJuz = "quran_minutes_per_juz_v1"
        static let lastRead = "quran_last_read_v1"
        static let bookmarks = "quran_bookmarks_v1"
        static let wirdProgress = "quran_wird_progress_v1"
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

        if let savedModeRaw = defaults.string(forKey: Keys.translationDisplayMode),
           let savedMode = QuranTranslationDisplayMode(rawValue: savedModeRaw) {
            self.translationDisplayMode = savedMode
        } else {
            let legacyShow = defaults.object(forKey: Keys.showTranslation) as? Bool ?? false
            self.translationDisplayMode = legacyShow ? .translationOnly : .none
        }

        let savedTransSize = defaults.double(forKey: Keys.translationFontSize)
        self.translationFontSize = savedTransSize >= 12 ? min(28, savedTransSize) : 15.0

        let savedTafsirRaw = defaults.string(forKey: Keys.selectedTafsir) ?? QuranTafsirSource.none.rawValue
        self.selectedTafsir = QuranTafsirSource(rawValue: savedTafsirRaw) ?? .none

        let savedTafsirSize = defaults.double(forKey: Keys.tafsirFontSize)
        self.tafsirFontSize = savedTafsirSize >= 14 ? min(34, savedTafsirSize) : 22.0

        let savedPanelFrac = defaults.double(forKey: Keys.tafsirPanelFraction)
        self.tafsirPanelFraction = savedPanelFrac >= 0.16 ? min(0.74, savedPanelFrac) : 0.36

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

    // MARK: - Search Normalization

    /// Lightweight normalization folding diacritics/tashkeel and unifying Arabic letter variants
    /// (أ/إ/آ/ٱ → ا, ة → ه, ى → ي) so Arabic and English Surah queries match forgivingly.
    nonisolated static func normalizedSearchText(_ input: String) -> String {
        let folded = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)

        var output = String.UnicodeScalarView()
        output.reserveCapacity(folded.unicodeScalars.count)

        for scalar in folded.unicodeScalars {
            let v = scalar.value
            // Strip Arabic combining marks / tashkeel, tatweel (0640), superscript alef (0670), and Quranic annotation marks
            if (0x0610...0x061A).contains(v)
                || (0x064B...0x065F).contains(v)
                || v == 0x0640
                || v == 0x0670
                || (0x06D6...0x06ED).contains(v)
                || scalar.properties.generalCategory == .nonspacingMark {
                continue
            }

            switch scalar {
            case "أ", "إ", "آ", "ٱ":
                output.append("ا")
            case "ة":
                output.append("ه")
            case "ى":
                output.append("ي")
            default:
                output.append(scalar)
            }
        }

        return String(output)
    }

    // MARK: - Daily Wird & Khatmah Tracking

    static func wirdDateKey(for date: Date) -> String {
        SharedPrayerCalculator.dayKeyString(for: date)
    }

    /// Manually logs +1 page read (e.g., from a physical Mushaf) in `DailyWirdSheet`.
    func logManualPageRead() {
        let key = Self.wirdDateKey(for: Date())
        wirdProgress.pagesReadByDay[key, default: 0] += 1
        wirdProgress.khatmahPagesCompleted = min(Self.totalMushafPages, wirdProgress.khatmahPagesCompleted + 1)
        wirdProgress.updatedAt = Date()
        persistWirdProgress(wirdProgress)
    }

    /// Automatically records a page transition while reading inside `QuranReaderView`.
    /// Deduplicates pages already counted today so scrolling back and forth doesn't double-count.
    func recordReaderPageTransition(to pageNumber: Int) {
        guard (1...Self.totalMushafPages).contains(pageNumber) else { return }
        let key = Self.wirdDateKey(for: Date())
        var visited = wirdProgress.visitedPagesByDay[key] ?? []
        guard !visited.contains(pageNumber) else { return }
        visited.append(pageNumber)
        wirdProgress.visitedPagesByDay[key] = visited
        wirdProgress.pagesReadByDay[key, default: 0] += 1
        wirdProgress.khatmahPagesCompleted = min(Self.totalMushafPages, wirdProgress.khatmahPagesCompleted + 1)
        wirdProgress.updatedAt = Date()
        persistWirdProgress(wirdProgress)
    }

    /// Resets overall Mushaf Khatmah progress back to 0 / 604 pages while preserving today's Wird goal & streak.
    func resetKhatmah() {
        wirdProgress.khatmahPagesCompleted = 0
        wirdProgress.updatedAt = Date()
        persistWirdProgress(wirdProgress)
    }

    /// Restores Last Read, Bookmarks, and Daily Wird / Khatmah state from an imported JSON backup.
    func restoreFromBackup(
        lastRead importedLastRead: QuranLastRead,
        bookmarks importedBookmarks: [QuranBookmark],
        wirdProgress importedWird: QuranWirdProgress
    ) {
        self.lastRead = importedLastRead
        persistLastRead(importedLastRead)

        // Merge bookmarks avoiding duplicate (surah, ayah) entries
        var mergedBookmarks = self.bookmarks
        for bm in importedBookmarks {
            if !mergedBookmarks.contains(where: { $0.surahNumber == bm.surahNumber && $0.ayahNumber == bm.ayahNumber }) {
                mergedBookmarks.append(bm)
            }
        }
        self.bookmarks = mergedBookmarks
        persistBookmarks()

        self.wirdProgress = importedWird
        persistWirdProgress(importedWird)
    }

    /// Finds the first `(surahNumber, ayahNumber)` located on a given Mushaf `pageNumber` (1...604).
    func firstAyah(onPage pageNumber: Int) -> (surahNumber: Int, ayahNumber: Int)? {
        let clamped = max(1, min(Self.totalMushafPages, pageNumber))
        for surah in surahs {
            if let match = surah.ayahs.first(where: { $0.page == clamped }) {
                return (surah.number, match.number)
            }
        }
        return nil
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

        // Daily Wird & Khatmah Progress
        var wirdCandidates: [QuranWirdProgress] = []
        if let localData = defaults.data(forKey: Keys.wirdProgress),
           let decoded = try? jsonDecoder.decode(QuranWirdProgress.self, from: localData) {
            wirdCandidates.append(decoded)
        }
        if let cloudData = kvStore.data(forKey: Keys.wirdProgress),
           let decoded = try? jsonDecoder.decode(QuranWirdProgress.self, from: cloudData) {
            wirdCandidates.append(decoded)
        }
        if let freshest = wirdCandidates.max(by: { $0.updatedAt < $1.updatedAt }) {
            self.wirdProgress = freshest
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

    private func persistWirdProgress(_ value: QuranWirdProgress) {
        guard let data = try? jsonEncoder.encode(value) else { return }
        UserDefaults.standard.set(data, forKey: Keys.wirdProgress)
        NSUbiquitousKeyValueStore.default.set(data, forKey: Keys.wirdProgress)
    }

    // MARK: - On-Demand Disk-Cached Tafsir Loader (Quran.com API v4 + Offline Sahih)

    private struct QuranComChapterTafsirResponse: Decodable {
        struct Item: Decodable {
            let verse_key: String?
            let text: String?
        }
        let tafsirs: [Item]
    }

    private struct QuranComSingleTafsirResponse: Decodable {
        struct Item: Decodable {
            let text: String?
        }
        let tafsir: Item?
    }

    private static var tafsirCacheDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("QuranTafsirCache", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func tafsirCacheFileURL(source: QuranTafsirSource, surahNumber: Int) -> URL {
        tafsirCacheDirectory.appendingPathComponent("\(source.rawValue)_s\(surahNumber).json")
    }

    static func tafsirCacheKey(source: QuranTafsirSource, surahNumber: Int, ayahNumber: Int) -> String {
        "\(source.rawValue)_\(surahNumber)_\(ayahNumber)"
    }

    func tafsirText(for surahNumber: Int, ayahNumber: Int, source: QuranTafsirSource? = nil) -> String? {
        let activeSource = source ?? selectedTafsir
        switch activeSource {
        case .none:
            return nil
        case .sahih:
            return ayah(surahNumber: surahNumber, ayahNumber: ayahNumber)?.englishText
        case .moyasar, .ibnKatheerArabic, .ibnKatheerEnglish, .sadi:
            return tafsirTextCache[Self.tafsirCacheKey(source: activeSource, surahNumber: surahNumber, ayahNumber: ayahNumber)]
        }
    }

    func isLoadingTafsir(surahNumber: Int, ayahNumber: Int, source: QuranTafsirSource? = nil) -> Bool {
        let activeSource = source ?? selectedTafsir
        guard activeSource.quranComTafsirId != nil else { return false }
        let surahKey = "\(activeSource.rawValue)_s\(surahNumber)"
        let ayahKey = Self.tafsirCacheKey(source: activeSource, surahNumber: surahNumber, ayahNumber: ayahNumber)
        return loadingTafsirKeys.contains(surahKey) || loadingTafsirKeys.contains(ayahKey)
    }

    func ensureTafsirLoaded(surahNumber: Int, ayahNumber: Int, source: QuranTafsirSource? = nil, forceReload: Bool = false) {
        let activeSource = source ?? selectedTafsir
        guard let tafsirId = activeSource.quranComTafsirId else { return }

        let ayahKey = Self.tafsirCacheKey(source: activeSource, surahNumber: surahNumber, ayahNumber: ayahNumber)
        if !forceReload, let existing = tafsirTextCache[ayahKey], !existing.isEmpty {
            return
        }

        let surahKey = "\(activeSource.rawValue)_s\(surahNumber)"

        // Fast path: check if surah chapter cache is already loaded in memory — if only this ayah is missing
        // (e.g. grouped commentary in Ibn Katheer or As-Sa'di), fetch just this ayah directly.
        if !forceReload && loadedSurahTafsirKeys.contains(surahKey) {
            fetchSingleAyahTafsir(tafsirId: tafsirId, source: activeSource, surahNumber: surahNumber, ayahNumber: ayahNumber)
            return
        }

        guard inFlightTafsirTasks[surahKey] == nil else { return }
        tafsirErrorMessage = nil
        loadingTafsirKeys.insert(surahKey)

        let cacheURL = Self.tafsirCacheFileURL(source: activeSource, surahNumber: surahNumber)
        let task = Task { [weak self] in
            // 1. Try disk cache first (instant offline!)
            if !forceReload,
               let diskData = try? Data(contentsOf: cacheURL),
               let cachedMap = try? JSONDecoder().decode([String: String].self, from: diskData),
               !cachedMap.isEmpty {
                await MainActor.run {
                    guard let self else { return }
                    for (aNumStr, text) in cachedMap {
                        self.tafsirTextCache["\(activeSource.rawValue)_\(surahNumber)_\(aNumStr)"] = text
                    }
                    self.loadedSurahTafsirKeys.insert(surahKey)
                    self.loadingTafsirKeys.remove(surahKey)
                    self.inFlightTafsirTasks.removeValue(forKey: surahKey)

                    if (self.tafsirTextCache[ayahKey] ?? "").isEmpty {
                        self.fetchSingleAyahTafsir(
                            tafsirId: tafsirId,
                            source: activeSource,
                            surahNumber: surahNumber,
                            ayahNumber: ayahNumber
                        )
                    }
                }
                return
            }

            // 2. Fetch full surah from Quran.com v4 API in one request and persist to disk cache
            guard let url = URL(string: "https://api.quran.com/api/v4/tafsirs/\(tafsirId)/by_chapter/\(surahNumber)?per_page=300") else {
                await MainActor.run {
                    self?.loadingTafsirKeys.remove(surahKey)
                    self?.inFlightTafsirTasks.removeValue(forKey: surahKey)
                }
                return
            }

            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 20
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    throw URLError(.badServerResponse)
                }
                let decoded = try JSONDecoder().decode(QuranComChapterTafsirResponse.self, from: data)
                var surahMap: [String: String] = [:]
                surahMap.reserveCapacity(decoded.tafsirs.count)

                for item in decoded.tafsirs {
                    guard let vKey = item.verse_key,
                          let ayahPart = vKey.split(separator: ":").last else { continue }
                    let cleaned = QuranTextHelper.plainTafsirText(from: item.text ?? "")
                    if !cleaned.isEmpty {
                        surahMap[String(ayahPart)] = cleaned
                    }
                }

                if let encoded = try? JSONEncoder().encode(surahMap) {
                    try? encoded.write(to: cacheURL, options: .atomic)
                }

                await MainActor.run {
                    guard let self else { return }
                    for (aNumStr, text) in surahMap {
                        self.tafsirTextCache["\(activeSource.rawValue)_\(surahNumber)_\(aNumStr)"] = text
                    }
                    self.loadedSurahTafsirKeys.insert(surahKey)
                    self.loadingTafsirKeys.remove(surahKey)
                    self.inFlightTafsirTasks.removeValue(forKey: surahKey)

                    if (self.tafsirTextCache[ayahKey] ?? "").isEmpty {
                        self.fetchSingleAyahTafsir(
                            tafsirId: tafsirId,
                            source: activeSource,
                            surahNumber: surahNumber,
                            ayahNumber: ayahNumber
                        )
                    }
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    self.loadingTafsirKeys.remove(surahKey)
                    self.inFlightTafsirTasks.removeValue(forKey: surahKey)
                    self.tafsirErrorMessage = "Could not load \(activeSource.shortName). Check your internet connection and tap Retry."
                }
            }
        }
        inFlightTafsirTasks[surahKey] = task
    }

    private func fetchSingleAyahTafsir(
        tafsirId: Int,
        source: QuranTafsirSource,
        surahNumber: Int,
        ayahNumber: Int
    ) {
        let ayahKey = Self.tafsirCacheKey(source: source, surahNumber: surahNumber, ayahNumber: ayahNumber)
        guard inFlightTafsirTasks[ayahKey] == nil else { return }
        loadingTafsirKeys.insert(ayahKey)

        let cacheURL = Self.tafsirCacheFileURL(source: source, surahNumber: surahNumber)
        let task = Task { [weak self] in
            guard let url = URL(string: "https://api.quran.com/api/v4/tafsirs/\(tafsirId)/by_ayah/\(surahNumber):\(ayahNumber)") else {
                await MainActor.run {
                    self?.loadingTafsirKeys.remove(ayahKey)
                    self?.inFlightTafsirTasks.removeValue(forKey: ayahKey)
                }
                return
            }

            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 15
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    throw URLError(.badServerResponse)
                }
                let decoded = try JSONDecoder().decode(QuranComSingleTafsirResponse.self, from: data)
                let cleaned = QuranTextHelper.plainTafsirText(from: decoded.tafsir?.text ?? "")

                if !cleaned.isEmpty {
                    var surahMap: [String: String] = [:]
                    if let diskData = try? Data(contentsOf: cacheURL),
                       let existing = try? JSONDecoder().decode([String: String].self, from: diskData) {
                        surahMap = existing
                    }
                    surahMap[String(ayahNumber)] = cleaned
                    if let encoded = try? JSONEncoder().encode(surahMap) {
                        try? encoded.write(to: cacheURL, options: .atomic)
                    }
                }

                await MainActor.run {
                    guard let self else { return }
                    if !cleaned.isEmpty {
                        self.tafsirTextCache[ayahKey] = cleaned
                    }
                    self.loadingTafsirKeys.remove(ayahKey)
                    self.inFlightTafsirTasks.removeValue(forKey: ayahKey)
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    self.loadingTafsirKeys.remove(ayahKey)
                    self.inFlightTafsirTasks.removeValue(forKey: ayahKey)
                }
            }
        }
        inFlightTafsirTasks[ayahKey] = task
    }
}
