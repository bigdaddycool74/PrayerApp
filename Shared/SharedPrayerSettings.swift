import Foundation
import Security
import SwiftUI
import Adhan
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Persisted snapshot shared between the main Prayer & Qibla app and its WidgetKit extension.
struct SharedPrayerSnapshot: Codable, Equatable {
    var latitude: Double = 45.5017
    var longitude: Double = -73.5673
    var cityName: String = "Montreal, QC"
    var authorityRawValue: String = "ISNA (North America)"
    var useHanafiAsr: Bool = false
    var appearanceModeRawValue: String = "Night Mode"
    var accentThemeRawValue: String = "Emerald"
    var hijriDayOffset: Int = 0
    var showHijriEventBadges: Bool = true
    var showEventEid: Bool = true
    var showEventArafah: Bool = true
    var showEventRamadan: Bool = true
    var showEventWhiteDays: Bool = true
    var showEventMonThuFasts: Bool = true
    var showEventNewYearAshura: Bool = true
    var showJumuahOnFridays: Bool = true
    var showAlKahfFridayShortcut: Bool = true
    var isLiveActivityEnabled: Bool = true
    var liveActivityLeadMinutes: Int = 30
    var liveActivityPostMinutes: Int = 10
    var updatedAt: Date = Date(timeIntervalSince1970: 0)

    enum CodingKeys: String, CodingKey {
        case latitude
        case longitude
        case cityName
        case authorityRawValue
        case useHanafiAsr
        case appearanceModeRawValue
        case accentThemeRawValue
        case hijriDayOffset
        case showHijriEventBadges
        case showEventEid
        case showEventArafah
        case showEventRamadan
        case showEventWhiteDays
        case showEventMonThuFasts
        case showEventNewYearAshura
        case showJumuahOnFridays
        case showAlKahfFridayShortcut
        case isLiveActivityEnabled
        case liveActivityLeadMinutes
        case liveActivityPostMinutes
        case updatedAt
    }

    init(
        latitude: Double = 45.5017,
        longitude: Double = -73.5673,
        cityName: String = "Montreal, QC",
        authorityRawValue: String = "ISNA (North America)",
        useHanafiAsr: Bool = false,
        appearanceModeRawValue: String = "Night Mode",
        accentThemeRawValue: String = "Emerald",
        hijriDayOffset: Int = 0,
        showHijriEventBadges: Bool = true,
        showEventEid: Bool = true,
        showEventArafah: Bool = true,
        showEventRamadan: Bool = true,
        showEventWhiteDays: Bool = true,
        showEventMonThuFasts: Bool = true,
        showEventNewYearAshura: Bool = true,
        showJumuahOnFridays: Bool = true,
        showAlKahfFridayShortcut: Bool = true,
        isLiveActivityEnabled: Bool = true,
        liveActivityLeadMinutes: Int = 30,
        liveActivityPostMinutes: Int = 10,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.cityName = cityName
        self.authorityRawValue = authorityRawValue
        self.useHanafiAsr = useHanafiAsr
        self.appearanceModeRawValue = appearanceModeRawValue
        self.accentThemeRawValue = accentThemeRawValue
        self.hijriDayOffset = max(-2, min(2, hijriDayOffset))
        self.showHijriEventBadges = showHijriEventBadges
        self.showEventEid = showEventEid
        self.showEventArafah = showEventArafah
        self.showEventRamadan = showEventRamadan
        self.showEventWhiteDays = showEventWhiteDays
        self.showEventMonThuFasts = showEventMonThuFasts
        self.showEventNewYearAshura = showEventNewYearAshura
        self.showJumuahOnFridays = showJumuahOnFridays
        self.showAlKahfFridayShortcut = showAlKahfFridayShortcut
        self.isLiveActivityEnabled = isLiveActivityEnabled
        self.liveActivityLeadMinutes = max(5, min(60, liveActivityLeadMinutes))
        self.liveActivityPostMinutes = max(0, min(30, liveActivityPostMinutes))
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude) ?? 45.5017
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude) ?? -73.5673
        cityName = try container.decodeIfPresent(String.self, forKey: .cityName) ?? "Montreal, QC"
        authorityRawValue = try container.decodeIfPresent(String.self, forKey: .authorityRawValue) ?? "ISNA (North America)"
        useHanafiAsr = try container.decodeIfPresent(Bool.self, forKey: .useHanafiAsr) ?? false
        appearanceModeRawValue = try container.decodeIfPresent(String.self, forKey: .appearanceModeRawValue) ?? "Night Mode"
        accentThemeRawValue = try container.decodeIfPresent(String.self, forKey: .accentThemeRawValue) ?? "Emerald"
        let rawOffset = try container.decodeIfPresent(Int.self, forKey: .hijriDayOffset) ?? 0
        hijriDayOffset = max(-2, min(2, rawOffset))
        showHijriEventBadges = try container.decodeIfPresent(Bool.self, forKey: .showHijriEventBadges) ?? true
        showEventEid = try container.decodeIfPresent(Bool.self, forKey: .showEventEid) ?? true
        showEventArafah = try container.decodeIfPresent(Bool.self, forKey: .showEventArafah) ?? true
        showEventRamadan = try container.decodeIfPresent(Bool.self, forKey: .showEventRamadan) ?? true
        showEventWhiteDays = try container.decodeIfPresent(Bool.self, forKey: .showEventWhiteDays) ?? true
        showEventMonThuFasts = try container.decodeIfPresent(Bool.self, forKey: .showEventMonThuFasts) ?? true
        showEventNewYearAshura = try container.decodeIfPresent(Bool.self, forKey: .showEventNewYearAshura) ?? true
        showJumuahOnFridays = try container.decodeIfPresent(Bool.self, forKey: .showJumuahOnFridays) ?? true
        showAlKahfFridayShortcut = try container.decodeIfPresent(Bool.self, forKey: .showAlKahfFridayShortcut) ?? true
        isLiveActivityEnabled = try container.decodeIfPresent(Bool.self, forKey: .isLiveActivityEnabled) ?? true
        let rawLead = try container.decodeIfPresent(Int.self, forKey: .liveActivityLeadMinutes) ?? 30
        liveActivityLeadMinutes = max(5, min(60, rawLead))
        let rawPost = try container.decodeIfPresent(Int.self, forKey: .liveActivityPostMinutes) ?? 10
        liveActivityPostMinutes = max(0, min(30, rawPost))
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date(timeIntervalSince1970: 1)
    }

    /// Compares all user-facing settings ignoring `updatedAt`.
    func hasSameContent(as other: SharedPrayerSnapshot) -> Bool {
        latitude == other.latitude &&
        longitude == other.longitude &&
        cityName == other.cityName &&
        authorityRawValue == other.authorityRawValue &&
        useHanafiAsr == other.useHanafiAsr &&
        appearanceModeRawValue == other.appearanceModeRawValue &&
        accentThemeRawValue == other.accentThemeRawValue &&
        hijriDayOffset == other.hijriDayOffset &&
        showHijriEventBadges == other.showHijriEventBadges &&
        showEventEid == other.showEventEid &&
        showEventArafah == other.showEventArafah &&
        showEventRamadan == other.showEventRamadan &&
        showEventWhiteDays == other.showEventWhiteDays &&
        showEventMonThuFasts == other.showEventMonThuFasts &&
        showEventNewYearAshura == other.showEventNewYearAshura &&
        showJumuahOnFridays == other.showJumuahOnFridays &&
        showAlKahfFridayShortcut == other.showAlKahfFridayShortcut &&
        isLiveActivityEnabled == other.isLiveActivityEnabled &&
        liveActivityLeadMinutes == other.liveActivityLeadMinutes &&
        liveActivityPostMinutes == other.liveActivityPostMinutes
    }
}

/// Resolves active App Group identifiers so data sharing works across FlareStore, Feather,
/// AltStore, SideStore, Sideloadly, and standard Xcode builds.
enum SharedAppGroup {
    /// Pre-provisioned App Group identifier from the user's signing certificate.
    static let primaryGroupID = "group.07ebc045030d1934.1"
    /// Legacy App Group fallback identifier.
    static let legacyGroupID = "group.com.bigdaddycool74.PrayerApp"

    static var candidateGroupIDs: [String] {
        var ids: [String] = [primaryGroupID, legacyGroupID]

        if let altGroups = Bundle.main.infoDictionary?["ALTAppGroups"] as? [String] {
            for group in altGroups where !ids.contains(group) {
                ids.append(group)
            }
        }

        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            let baseID: String
            if let range = bundleID.range(of: ".widget", options: [.backwards, .caseInsensitive]) {
                baseID = String(bundleID[..<range.lowerBound])
            } else if let range = bundleID.range(of: ".PrayerWidgets", options: [.backwards, .caseInsensitive]) {
                baseID = String(bundleID[..<range.lowerBound])
            } else {
                baseID = bundleID
            }
            let derived = "group.\(baseID)"
            if !ids.contains(derived) {
                ids.append(derived)
            }
        }

        return ids
    }
}

/// Resilient 4-channel store for syncing settings and location between the app and widgets:
/// 1. App Group Container JSON File (`group.07ebc045030d1934.1/prayer_widget_state.json`)
/// 2. App Group UserDefaults (`UserDefaults(suiteName: "group.07ebc045030d1934.1")` + dynamic fallbacks)
/// 3. iCloud Key-Value Store (`NSUbiquitousKeyValueStore.default`)
/// 4. Shared Keychain (`kSecClassGenericPassword`)
enum SharedPrayerStore {
    private static let snapshotKey = "shared_prayer_snapshot_v1"
    private static let sharedContainerFileName = "prayer_widget_state.json"
    private static let ubiquitousKVStoreKey = "prayerapp.widget.sharedSnapshot.v1.json"
    private static let keychainService = "com.bigdaddycool74.prayerapp.shared.widget.v1"
    private static let keychainAccount = "prayerSnapshotPayload"

    static func load() -> SharedPrayerSnapshot {
        var candidates: [SharedPrayerSnapshot] = []

        // Channel 1: App Group Shared Container JSON File
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(sharedContainerFileName)
                if let data = try? Data(contentsOf: fileURL),
                   let decoded = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: data) {
                    candidates.append(decoded)
                }
            }
        }

        // Channel 2: App Group UserDefaults + standard fallback
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let suite = UserDefaults(suiteName: groupID),
               let data = suite.data(forKey: snapshotKey),
               let decoded = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: data) {
                candidates.append(decoded)
            }
        }
        if let standardData = UserDefaults.standard.data(forKey: snapshotKey),
           let decoded = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: standardData) {
            candidates.append(decoded)
        }

        // Channel 3: NSUbiquitousKeyValueStore.default
        let kvStore = NSUbiquitousKeyValueStore.default
        _ = kvStore.synchronize()
        if let kvData = kvStore.data(forKey: ubiquitousKVStoreKey),
           let decoded = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: kvData) {
            candidates.append(decoded)
        } else if let kvString = kvStore.string(forKey: "\(ubiquitousKVStoreKey).str"),
                  let kvData = kvString.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: kvData) {
            candidates.append(decoded)
        }

        // Channel 4: Shared Keychain fallback
        if let keychainData = readFromSharedKeychain(),
           let decoded = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: keychainData) {
            candidates.append(decoded)
        }

        if let latest = candidates.max(by: { $0.updatedAt < $1.updatedAt }) {
            return latest
        }

        return SharedPrayerSnapshot()
    }

    static func save(_ snapshot: SharedPrayerSnapshot, reloadWidgets: Bool = true) {
        var stamped = snapshot
        if stamped.updatedAt.timeIntervalSince1970 <= 0 {
            stamped.updatedAt = Date()
        }
        guard let encoded = try? JSONEncoder().encode(stamped) else { return }

        // Channel 1: App Group Shared Container JSON File
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(sharedContainerFileName)
                try? encoded.write(to: fileURL, options: [.atomic])
            }
        }

        // Channel 2: App Group UserDefaults + standard fallback
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let suite = UserDefaults(suiteName: groupID) {
                suite.set(encoded, forKey: snapshotKey)
                suite.synchronize()
            }
        }
        UserDefaults.standard.set(encoded, forKey: snapshotKey)
        UserDefaults.standard.synchronize()

        // Channel 3: NSUbiquitousKeyValueStore.default
        let kvStore = NSUbiquitousKeyValueStore.default
        kvStore.set(encoded, forKey: ubiquitousKVStoreKey)
        if let jsonString = String(data: encoded, encoding: .utf8) {
            kvStore.set(jsonString, forKey: "\(ubiquitousKVStoreKey).str")
        }
        _ = kvStore.synchronize()

        // Channel 4: Shared Keychain
        writeToSharedKeychain(encoded)

        if reloadWidgets {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadTimelines(ofKind: "PrayerTimesWidget")
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    static func update(_ mutate: (inout SharedPrayerSnapshot) -> Void, reloadWidgets: Bool = true) {
        let original = load()
        var snapshot = original
        mutate(&snapshot)
        guard !snapshot.hasSameContent(as: original) else { return }
        snapshot.updatedAt = Date()
        save(snapshot, reloadWidgets: reloadWidgets)
    }

    // MARK: - Keychain Helpers

    private static func writeToSharedKeychain(_ data: Data) {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let status = SecItemUpdate(baseQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    private static func readFromSharedKeychain() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return data
    }
}

/// Timestamped wrapper for daily prayer completion logs shared between the main app and interactive widgets.
struct SharedPrayerCompletionRecord: Codable, Equatable {
    var log: [String: [String]] = [:]
    var updatedAt: Date = Date(timeIntervalSince1970: 0)
}

/// Resilient 4-channel store for syncing daily prayer check-ins (`yyyy-MM-dd` -> `[PrayerSlot.rawValue]`)
/// between the main Prayer tab and interactive Home Screen widgets.
enum SharedPrayerCompletionStore {
    private static let legacyStandardKey = "prayer_completion_log_v1"
    private static let legacyMigratedFlagKey = "prayer_completion_legacy_migrated_v2"
    private static let recordKey = "shared_prayer_completion_record_v1"
    private static let sharedContainerFileName = "prayer_completion_log_v1.json"
    private static let ubiquitousKVStoreKey = "prayerapp.widget.completionRecord.v1.json"
    private static let keychainService = "com.bigdaddycool74.prayerapp.shared.completion.v1"
    private static let keychainAccount = "prayerCompletionPayload"

    static func dateKey(for date: Date) -> String {
        SharedPrayerCalculator.dayKeyString(for: date)
    }

    /// Normalizes any prayer slot key (e.g. "fajr" or "Fajr") to canonical obligatory rawValue.
    static func canonicalSlotRawValue(_ raw: String) -> String? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "fajr": return WidgetPrayerSlot.fajr.rawValue
        case "dhuhr": return WidgetPrayerSlot.dhuhr.rawValue
        case "asr": return WidgetPrayerSlot.asr.rawValue
        case "maghrib": return WidgetPrayerSlot.maghrib.rawValue
        case "isha": return WidgetPrayerSlot.isha.rawValue
        default: return nil
        }
    }

    /// One-time non-destructive migration that reads legacy `prayer_completion_log_v1` records from
    /// `UserDefaults.standard` (and any App Group suites) and union-merges them into the shared
    /// `SharedAppGroup` store without overwriting any newly logged prayers from today.
    @discardableResult
    static func migrateLegacyIfNeeded() -> [String: Set<String>] {
        let existingShared = loadLog()
        guard !UserDefaults.standard.bool(forKey: legacyMigratedFlagKey) else {
            return existingShared
        }

        var legacyDictionaries: [[String: [String]]] = []
        if let standardLegacy = UserDefaults.standard.dictionary(forKey: legacyStandardKey) as? [String: [String]],
           !standardLegacy.isEmpty {
            legacyDictionaries.append(standardLegacy)
        }
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let suite = UserDefaults(suiteName: groupID),
               let suiteLegacy = suite.dictionary(forKey: legacyStandardKey) as? [String: [String]],
               !suiteLegacy.isEmpty {
                legacyDictionaries.append(suiteLegacy)
            }
        }

        var merged = existingShared
        for legacyDict in legacyDictionaries {
            for (dayKey, rawSlots) in legacyDict {
                let normalized = rawSlots.compactMap(canonicalSlotRawValue)
                guard !normalized.isEmpty else { continue }
                var daySet = merged[dayKey] ?? []
                daySet.formUnion(normalized)
                merged[dayKey] = daySet
            }
        }

        if merged != existingShared || (!merged.isEmpty && !hasSharedRecord()) {
            saveLog(merged, reloadWidgets: true)
        }

        UserDefaults.standard.set(true, forKey: legacyMigratedFlagKey)
        return merged
    }

    private static func hasSharedRecord() -> Bool {
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(sharedContainerFileName)
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    return true
                }
            }
            if let suite = UserDefaults(suiteName: groupID), suite.data(forKey: recordKey) != nil {
                return true
            }
        }
        return UserDefaults.standard.data(forKey: recordKey) != nil
    }

    static func loadLog() -> [String: Set<String>] {
        var candidates: [SharedPrayerCompletionRecord] = []

        // Channel 1: App Group Shared Container JSON File (uncached so cross-process widget writes are immediately visible)
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(sharedContainerFileName)
                if let data = try? Data(contentsOf: fileURL, options: .uncached),
                   let decoded = try? JSONDecoder().decode(SharedPrayerCompletionRecord.self, from: data) {
                    candidates.append(decoded)
                }
            }
        }

        // Channel 2: App Group UserDefaults + standard fallback
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let suite = UserDefaults(suiteName: groupID),
               let data = suite.data(forKey: recordKey),
               let decoded = try? JSONDecoder().decode(SharedPrayerCompletionRecord.self, from: data) {
                candidates.append(decoded)
            }
        }
        if let standardData = UserDefaults.standard.data(forKey: recordKey),
           let decoded = try? JSONDecoder().decode(SharedPrayerCompletionRecord.self, from: standardData) {
            candidates.append(decoded)
        }

        // Channel 3: NSUbiquitousKeyValueStore.default
        let kvStore = NSUbiquitousKeyValueStore.default
        _ = kvStore.synchronize()
        if let kvData = kvStore.data(forKey: ubiquitousKVStoreKey),
           let decoded = try? JSONDecoder().decode(SharedPrayerCompletionRecord.self, from: kvData) {
            candidates.append(decoded)
        }

        // Channel 4: Shared Keychain
        if let keychainData = readFromSharedKeychain(),
           let decoded = try? JSONDecoder().decode(SharedPrayerCompletionRecord.self, from: keychainData) {
            candidates.append(decoded)
        }

        if let latest = candidates.max(by: { $0.updatedAt < $1.updatedAt }) {
            var parsed: [String: Set<String>] = [:]
            for (k, v) in latest.log {
                let normalized = Set(v.compactMap(canonicalSlotRawValue))
                if !normalized.isEmpty {
                    parsed[k] = normalized
                }
            }
            return parsed
        }

        // Fallback if no shared record exists yet: read legacy standard dictionary without losing history
        if let raw = UserDefaults.standard.dictionary(forKey: legacyStandardKey) as? [String: [String]] {
            var parsed: [String: Set<String>] = [:]
            for (k, v) in raw {
                let normalized = Set(v.compactMap(canonicalSlotRawValue))
                if !normalized.isEmpty {
                    parsed[k] = normalized
                }
            }
            return parsed
        }

        return [:]
    }

    static func saveLog(_ log: [String: Set<String>], reloadWidgets: Bool = true) {
        var serializable: [String: [String]] = [:]
        for (k, v) in log {
            let normalized = Array(Set(v.compactMap(canonicalSlotRawValue)))
            if !normalized.isEmpty {
                serializable[k] = normalized
            }
        }
        let record = SharedPrayerCompletionRecord(log: serializable, updatedAt: Date())
        guard let encoded = try? JSONEncoder().encode(record) else { return }

        // Channel 1: App Group Shared Container JSON File
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(sharedContainerFileName)
                try? encoded.write(to: fileURL, options: [.atomic])
            }
        }

        // Channel 2: App Group UserDefaults + standard fallback (never overwrite legacyStandardKey!)
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let suite = UserDefaults(suiteName: groupID) {
                suite.set(encoded, forKey: recordKey)
                suite.synchronize()
            }
        }
        UserDefaults.standard.set(encoded, forKey: recordKey)
        UserDefaults.standard.synchronize()

        // Channel 3: NSUbiquitousKeyValueStore.default
        let kvStore = NSUbiquitousKeyValueStore.default
        kvStore.set(encoded, forKey: ubiquitousKVStoreKey)
        _ = kvStore.synchronize()

        // Channel 4: Shared Keychain
        writeToSharedKeychain(encoded)

        if reloadWidgets {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadTimelines(ofKind: "PrayerCheckInSmallWidget")
            WidgetCenter.shared.reloadTimelines(ofKind: "PrayerCheckInMediumWidget")
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    static func completedSlots(for date: Date) -> Set<String> {
        let key = dateKey(for: date)
        return loadLog()[key] ?? []
    }

    @discardableResult
    static func toggle(
        slotRawValue: String,
        for date: Date = Date(),
        allowedSlots: Set<String>? = nil,
        reloadWidgets: Bool = true
    ) -> Bool {
        guard let canonical = canonicalSlotRawValue(slotRawValue) else { return false }
        if let allowedSlots, !allowedSlots.contains(canonical) {
            return false
        }
        let key = dateKey(for: date)
        var log = loadLog()
        var set = log[key] ?? []
        if let allowedSlots {
            set = set.intersection(allowedSlots)
        }
        let nowCompleted: Bool
        if set.contains(canonical) {
            set.remove(canonical)
            nowCompleted = false
        } else {
            set.insert(canonical)
            nowCompleted = true
        }
        log[key] = set
        saveLog(log, reloadWidgets: reloadWidgets)
        return nowCompleted
    }

    private static func writeToSharedKeychain(_ data: Data) {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let status = SecItemUpdate(baseQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    private static func readFromSharedKeychain() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return data
    }
}

/// Prayer slots used by the WidgetKit extension (standalone from main-app managers).
enum WidgetPrayerSlot: String, CaseIterable, Identifiable {
    case fajr = "Fajr"
    case sunrise = "Sunrise"
    case dhuhr = "Dhuhr"
    case asr = "Asr"
    case maghrib = "Maghrib"
    case isha = "Isha"

    var id: String { rawValue }
    var displayName: String { rawValue }
    var isObligatory: Bool { self != .sunrise }

    func displayName(on date: Date, useJumuah: Bool) -> String {
        if self == .dhuhr && useJumuah && SharedPrayerCalculator.isFriday(date) {
            return "Jumu'ah"
        }
        return rawValue
    }

    var systemIcon: String {
        switch self {
        case .fajr: return "sunrise.fill"
        case .sunrise: return "sun.horizon.fill"
        case .dhuhr: return "sun.max.fill"
        case .asr: return "sun.min.fill"
        case .maghrib: return "sunset.fill"
        case .isha: return "moon.stars.fill"
        }
    }

    init?(adhanPrayer: Prayer) {
        switch adhanPrayer {
        case .fajr: self = .fajr
        case .sunrise: self = .sunrise
        case .dhuhr: self = .dhuhr
        case .asr: self = .asr
        case .maghrib: self = .maghrib
        case .isha: self = .isha
        }
    }
}

/// Single row rendered in the Small and Medium prayer widgets.
struct WidgetPrayerRow: Identifiable, Equatable {
    let slot: WidgetPrayerSlot
    let time: Date
    let isCurrent: Bool
    let isNext: Bool

    var id: String { slot.id }
}

/// Visual category and color palette for Hijri calendar event pills and calendar dots.
enum HijriEventCategory: String, Equatable {
    case eid
    case arafah
    case ramadan
    case whiteDays
    case monThuFast
    case newYearAshura

    var primaryColor: Color {
        switch self {
        case .eid:
            return Color(red: 0.063, green: 0.725, blue: 0.506)   // Emerald #10B981
        case .arafah:
            return Color(red: 0.961, green: 0.620, blue: 0.043)   // Amber-Gold #F59E0B
        case .ramadan, .newYearAshura:
            return Color(red: 0.831, green: 0.686, blue: 0.216)   // Warm Gold #D4AF37
        case .whiteDays:
            return Color(red: 0.898, green: 0.906, blue: 0.922)   // Silver-White #E5E7EB
        case .monThuFast:
            return Color(red: 0.220, green: 0.741, blue: 0.973)   // Sky-Blue #38BDF8
        }
    }

    var secondaryColor: Color {
        switch self {
        case .eid:
            return Color(red: 0.831, green: 0.686, blue: 0.216)   // Warm Gold #D4AF37
        default:
            return primaryColor
        }
    }

    /// High-contrast foreground color suitable for both dark and light themes.
    func badgeTextColor(isDark: Bool) -> Color {
        switch self {
        case .whiteDays:
            return isDark ? primaryColor : Color(red: 0.32, green: 0.36, blue: 0.42)
        case .eid:
            return isDark ? Color(red: 0.20, green: 0.86, blue: 0.64) : Color(red: 0.04, green: 0.56, blue: 0.39)
        case .arafah:
            return isDark ? primaryColor : Color(red: 0.74, green: 0.45, blue: 0.02)
        case .ramadan, .newYearAshura:
            return isDark ? Color(red: 0.92, green: 0.78, blue: 0.34) : Color(red: 0.62, green: 0.48, blue: 0.08)
        case .monThuFast:
            return isDark ? primaryColor : Color(red: 0.05, green: 0.49, blue: 0.73)
        }
    }
}

/// Active Hijri calendar event badge displayed on the Prayer tab Date Card and Calendar picker.
struct HijriEventBadge: Equatable {
    let title: String
    let category: HijriEventCategory
    let icon: String
}

/// Pure, thread-safe calculation and theming helpers shared by WidgetKit views & timeline provider.
enum SharedPrayerCalculator {
    static let gregorianCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        return cal
    }()

    static let hijriCalendar: Calendar = {
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.firstWeekday = 2
        return cal
    }()

    static func adhanParameters(authorityRawValue: String, useHanafiAsr: Bool) -> CalculationParameters {
        var params: CalculationParameters
        switch authorityRawValue {
        case "Muslim World League":
            params = CalculationMethod.muslimWorldLeague.params
        case "Umm al-Qura (Mecca)":
            params = CalculationMethod.ummAlQura.params
        case "Egyptian General Authority":
            params = CalculationMethod.egyptian.params
        case "Univ. of Islamic Sciences, Karachi":
            params = CalculationMethod.karachi.params
        case "Moonsighting Committee":
            params = CalculationMethod.moonsightingCommittee.params
        default:
            params = CalculationMethod.northAmerica.params
        }
        params.madhab = useHanafiAsr ? .hanafi : .shafi
        return params
    }

    static func prayerTimes(for date: Date, snapshot: SharedPrayerSnapshot) -> PrayerTimes? {
        let coords = Coordinates(latitude: snapshot.latitude, longitude: snapshot.longitude)
        let comps = gregorianCalendar.dateComponents([.year, .month, .day], from: date)
        let params = adhanParameters(authorityRawValue: snapshot.authorityRawValue, useHanafiAsr: snapshot.useHanafiAsr)
        return PrayerTimes(coordinates: coords, date: comps, calculationParameters: params)
    }

    private static let hijriFullFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = hijriCalendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMMM yyyy 'AH'"
        return formatter
    }()

    private static let hijriDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = hijriCalendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d"
        return formatter
    }()

    private static let hijriMonthYearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = hijriCalendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM yyyy 'AH'"
        return formatter
    }()

    private static let timeWithPeriodFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private static let timeWithoutPeriodFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm"
        return formatter
    }()

    private static let dayKeyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func dayKeyString(for date: Date) -> String {
        dayKeyFormatter.string(from: date)
    }

    static func isFriday(_ date: Date) -> Bool {
        gregorianCalendar.component(.weekday, from: date) == 6
    }

    static func hijriAdjustedDate(for date: Date, dayOffset: Int) -> Date {
        guard dayOffset != 0 else { return date }
        return gregorianCalendar.date(byAdding: .day, value: dayOffset, to: date) ?? date
    }

    static func hijriDateString(for date: Date, dayOffset: Int = 0) -> String {
        hijriFullFormatter.string(from: hijriAdjustedDate(for: date, dayOffset: dayOffset))
    }

    static func hijriDayAndMonthYear(for date: Date, dayOffset: Int = 0) -> (day: String, monthYear: String) {
        let adjusted = hijriAdjustedDate(for: date, dayOffset: dayOffset)
        return (hijriDayFormatter.string(from: adjusted), hijriMonthYearFormatter.string(from: adjusted))
    }

    static func hijriMonthYearString(for adjustedDate: Date) -> String {
        hijriMonthYearFormatter.string(from: adjustedDate)
    }

    /// Evaluates whether a Gregorian `date` (with `dayOffset` applied to its Hijri date)
    /// matches any enabled Islamic calendar event.
    static func hijriEvent(
        for date: Date,
        dayOffset: Int,
        showMaster: Bool,
        showEid: Bool,
        showArafah: Bool,
        showRamadan: Bool,
        showWhiteDays: Bool,
        showMonThuFasts: Bool,
        showNewYearAshura: Bool
    ) -> HijriEventBadge? {
        guard showMaster else { return nil }

        let adjusted = hijriAdjustedDate(for: date, dayOffset: dayOffset)
        let hijriComps = hijriCalendar.dateComponents([.month, .day], from: adjusted)
        guard let month = hijriComps.month, let day = hijriComps.day else { return nil }

        let isEidOrTashreeq = (month == 10 && day == 1) || (month == 12 && (10...13).contains(day))

        // 1. Eid al-Fitr & Eid al-Adha / Tashreeq
        if showEid {
            if month == 10 && day == 1 {
                return HijriEventBadge(title: "Eid al-Fitr", category: .eid, icon: "sparkles")
            }
            if month == 12 && day == 10 {
                return HijriEventBadge(title: "Eid al-Adha", category: .eid, icon: "sparkles")
            }
            if month == 12 && (11...13).contains(day) {
                return HijriEventBadge(title: "Days of Tashreeq", category: .eid, icon: "sparkles")
            }
        }

        // 2. Day of Arafah (9 Dhul Hijjah)
        if showArafah && month == 12 && day == 9 {
            return HijriEventBadge(title: "Day of Arafah", category: .arafah, icon: "sun.max.fill")
        }

        // 3. Ramadan & Last 10 Nights (1-30 Ramadan)
        if showRamadan && month == 9 {
            if day >= 21 {
                return HijriEventBadge(title: "Last 10 Nights • Ramadan", category: .ramadan, icon: "moon.stars.fill")
            } else if day == 1 {
                return HijriEventBadge(title: "Ramadan Begins", category: .ramadan, icon: "moon.stars.fill")
            } else {
                return HijriEventBadge(title: "Ramadan • Day \(day)", category: .ramadan, icon: "moon.stars.fill")
            }
        }

        // 4. Islamic New Year & Ashura (1, 9, 10 Muharram)
        if showNewYearAshura && month == 1 {
            if day == 1 {
                return HijriEventBadge(title: "Islamic New Year", category: .newYearAshura, icon: "star.fill")
            }
            if day == 9 {
                return HijriEventBadge(title: "Tasu'a • 9 Muharram", category: .newYearAshura, icon: "moon.fill")
            }
            if day == 10 {
                return HijriEventBadge(title: "Day of Ashura", category: .newYearAshura, icon: "moon.fill")
            }
        }

        // 5. White Days / Ayyam al-Beed (13, 14, 15 outside Ramadan & Eid/Tashreeq)
        if showWhiteDays && month != 9 && !isEidOrTashreeq && (13...15).contains(day) {
            return HijriEventBadge(title: "White Days", category: .whiteDays, icon: "moon.circle.fill")
        }

        // 6. Monday & Thursday Sunnah Fasts (outside Ramadan & Eid/Tashreeq)
        if showMonThuFasts && month != 9 && !isEidOrTashreeq {
            let weekday = gregorianCalendar.component(.weekday, from: date)
            if weekday == 2 {
                return HijriEventBadge(title: "Monday Sunnah Fast", category: .monThuFast, icon: "sun.haze.fill")
            }
            if weekday == 5 {
                return HijriEventBadge(title: "Thursday Sunnah Fast", category: .monThuFast, icon: "sun.haze.fill")
            }
        }

        return nil
    }

    static func formattedTime(_ date: Date, includePeriod: Bool = true) -> String {
        (includePeriod ? timeWithPeriodFormatter : timeWithoutPeriodFormatter).string(from: date)
    }

    static func themeAccentColor(rawValue: String) -> Color {
        switch rawValue {
        case "Desert Gold":
            return Color(red: 0.90, green: 0.72, blue: 0.29)
        case "Ocean Blue":
            return Color(red: 0.22, green: 0.74, blue: 0.97)
        case "Amethyst":
            return Color(red: 0.65, green: 0.55, blue: 0.98)
        case "Sunset Coral":
            return Color(red: 0.98, green: 0.44, blue: 0.52)
        default:
            return Color(red: 0.36, green: 0.84, blue: 0.65)
        }
    }

    static func resolveIsDark(appearanceRawValue: String, systemScheme: ColorScheme) -> Bool {
        switch appearanceRawValue {
        case "Day Mode": return false
        case "Night Mode": return true
        default: return systemScheme == .dark
        }
    }
}
