import Foundation
import SwiftUI
import UniformTypeIdentifiers
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Versioned, human-readable JSON payload capturing all PrayerApp user progress and preferences.
struct PrayerAppBackupPayload: Codable {
    let schemaVersion: Int
    let exportedAt: Date
    let appVersion: String
    let sharedPrayerSettings: SharedPrayerSnapshot
    let prayerCompletionLog: [String: [String]]
    let quranLastRead: QuranLastRead
    let quranBookmarks: [QuranBookmark]
    let quranWirdProgress: QuranWirdProgress
    let adhkarDailyCounts: [String: [String: Int]]
    let notificationsEnabled: Bool
    let selectedAthanReciterID: String
    let notificationModesByPrayer: [String: String]
    let ramadanFastState: RamadanFastState?
}

struct BackupRestoreSummary {
    let prayerDaysCount: Int
    let bookmarksCount: Int
    let pagesToday: Int
}

/// SwiftUI `FileDocument` wrapper for exporting `PrayerApp-Backup-YYYY-MM-DD.json` via `.fileExporter`.
struct PrayerAppBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum BackupManagerError: LocalizedError {
    case unreadableFile
    case unsupportedSchema(Int)

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "Could not read the selected backup file."
        case .unsupportedSchema(let version):
            return "This backup uses a newer schema version (\(version)) than this app supports."
        }
    }
}

/// Offline-first JSON backup & restore coordinator for iCloud Drive / Files.
@MainActor
enum BackupManager {
    private static let currentSchemaVersion = 1
    private static let adhkarPrefix = "adhkar_counts_"

    static func defaultBackupFilename(for date: Date = Date()) -> String {
        "PrayerApp-Backup-\(SharedPrayerCompletionStore.dateKey(for: date)).json"
    }

    static func makeExportDocument(
        quranManager: QuranManager,
        notificationManager: NotificationManager
    ) throws -> PrayerAppBackupDocument {
        let snapshot = SharedPrayerStore.load()
        let completionLogSet = SharedPrayerCompletionStore.loadLog()
        var serializableLog: [String: [String]] = [:]
        for (day, slots) in completionLogSet {
            serializableLog[day] = Array(slots).sorted()
        }

        // Gather all persisted Adhkar daily progress dictionaries from UserDefaults.standard
        var adhkarCounts: [String: [String: Int]] = [:]
        for (key, value) in UserDefaults.standard.dictionaryRepresentation() where key.hasPrefix(adhkarPrefix) {
            if let dict = value as? [String: Int], !dict.isEmpty {
                adhkarCounts[key] = dict
            }
        }

        var modesRaw: [String: String] = [:]
        for slot in PrayerSlot.allCases {
            modesRaw[slot.rawValue] = notificationManager.mode(for: slot).rawValue
        }

        let payload = PrayerAppBackupPayload(
            schemaVersion: currentSchemaVersion,
            exportedAt: Date(),
            appVersion: ThemeManager.appVersion,
            sharedPrayerSettings: snapshot,
            prayerCompletionLog: serializableLog,
            quranLastRead: quranManager.lastRead,
            quranBookmarks: quranManager.bookmarks,
            quranWirdProgress: quranManager.wirdProgress,
            adhkarDailyCounts: adhkarCounts,
            notificationsEnabled: notificationManager.isPrayerNotificationsEnabled,
            selectedAthanReciterID: notificationManager.selectedAthanReciterID,
            notificationModesByPrayer: modesRaw,
            ramadanFastState: RamadanFastPersistence.load()
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        return PrayerAppBackupDocument(data: data)
    }

    static func restoreBackup(
        from url: URL,
        prayerManager: PrayerManager,
        notificationManager: NotificationManager,
        quranManager: QuranManager,
        themeManager: ThemeManager,
        liveActivityManager: LiveActivityManager,
        ramadanFastStore: RamadanFastStore
    ) async throws -> BackupRestoreSummary {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        guard let data = try? Data(contentsOf: url) else {
            throw BackupManagerError.unreadableFile
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(PrayerAppBackupPayload.self, from: data)

        guard payload.schemaVersion <= currentSchemaVersion else {
            throw BackupManagerError.unsupportedSchema(payload.schemaVersion)
        }

        // 1. Merge prayer completion history non-destructively into SharedAppGroup
        var mergedLog = SharedPrayerCompletionStore.loadLog()
        for (dayKey, slots) in payload.prayerCompletionLog {
            let canonical = slots.compactMap(SharedPrayerCompletionStore.canonicalSlotRawValue)
            guard !canonical.isEmpty else { continue }
            var daySet = mergedLog[dayKey] ?? []
            daySet.formUnion(canonical)
            mergedLog[dayKey] = daySet
        }
        SharedPrayerCompletionStore.saveLog(mergedLog, reloadWidgets: true)
        prayerManager.reloadCompletionLogFromSharedStore()

        // 2. Restore SharedPrayerSnapshot into SharedAppGroup & live managers
        var restoredSnapshot = payload.sharedPrayerSettings
        restoredSnapshot.updatedAt = Date()
        SharedPrayerStore.save(restoredSnapshot, reloadWidgets: true)

        if let parsedAuthority = CalculationAuthority(rawValue: restoredSnapshot.authorityRawValue) {
            prayerManager.authority = parsedAuthority
        }
        prayerManager.useHanafiAsr = restoredSnapshot.useHanafiAsr
        prayerManager.hijriDayOffset = restoredSnapshot.hijriDayOffset
        prayerManager.showHijriEventBadges = restoredSnapshot.showHijriEventBadges
        prayerManager.showEventEid = restoredSnapshot.showEventEid
        prayerManager.showEventArafah = restoredSnapshot.showEventArafah
        prayerManager.showEventRamadan = restoredSnapshot.showEventRamadan
        prayerManager.showEventWhiteDays = restoredSnapshot.showEventWhiteDays
        prayerManager.showEventMonThuFasts = restoredSnapshot.showEventMonThuFasts
        prayerManager.showEventNewYearAshura = restoredSnapshot.showEventNewYearAshura
        prayerManager.showJumuahOnFridays = restoredSnapshot.showJumuahOnFridays
        prayerManager.showAlKahfFridayShortcut = restoredSnapshot.showAlKahfFridayShortcut

        if let parsedAppearance = AppearanceMode(rawValue: restoredSnapshot.appearanceModeRawValue) {
            themeManager.appearanceMode = parsedAppearance
        }
        if let parsedAccent = AccentTheme(rawValue: restoredSnapshot.accentThemeRawValue) {
            themeManager.accentTheme = parsedAccent
        }

        liveActivityManager.isLiveActivityEnabled = restoredSnapshot.isLiveActivityEnabled
        liveActivityManager.leadMinutes = restoredSnapshot.liveActivityLeadMinutes
        liveActivityManager.postMinutes = restoredSnapshot.liveActivityPostMinutes

        // 3. Restore Quran Last Read, Bookmarks, and Daily Wird / Khatmah progress
        quranManager.restoreFromBackup(
            lastRead: payload.quranLastRead,
            bookmarks: payload.quranBookmarks,
            wirdProgress: payload.quranWirdProgress
        )

        // 4. Restore Adhkar daily progress
        for (key, counts) in payload.adhkarDailyCounts where key.hasPrefix(adhkarPrefix) {
            UserDefaults.standard.set(counts, forKey: key)
        }

        // 5. Restore Notification settings & reschedule rolling queue
        notificationManager.restoreFromBackup(
            isEnabled: payload.notificationsEnabled,
            reciterID: payload.selectedAthanReciterID,
            modesRaw: payload.notificationModesByPrayer
        )
        await notificationManager.rescheduleNotifications()

        // 5b. Restore Ramadan fasting & Qada records if present in backup
        if let restoredRamadan = payload.ramadanFastState {
            ramadanFastStore.restoreFromBackup(restoredRamadan)
        }

        // 6. Reload all WidgetKit timelines
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif

        return BackupRestoreSummary(
            prayerDaysCount: mergedLog.count,
            bookmarksCount: quranManager.bookmarks.count,
            pagesToday: quranManager.pagesReadToday
        )
    }
}
