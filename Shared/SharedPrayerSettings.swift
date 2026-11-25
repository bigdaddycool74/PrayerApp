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
    var updatedAt: Date = Date(timeIntervalSince1970: 0)

    enum CodingKeys: String, CodingKey {
        case latitude
        case longitude
        case cityName
        case authorityRawValue
        case useHanafiAsr
        case appearanceModeRawValue
        case accentThemeRawValue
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
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.cityName = cityName
        self.authorityRawValue = authorityRawValue
        self.useHanafiAsr = useHanafiAsr
        self.appearanceModeRawValue = appearanceModeRawValue
        self.accentThemeRawValue = accentThemeRawValue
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
        accentThemeRawValue == other.accentThemeRawValue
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

    static func hijriDateString(for date: Date) -> String {
        hijriFullFormatter.string(from: date)
    }

    static func hijriDayAndMonthYear(for date: Date) -> (day: String, monthYear: String) {
        (hijriDayFormatter.string(from: date), hijriMonthYearFormatter.string(from: date))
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
