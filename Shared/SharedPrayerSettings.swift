import Foundation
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
}

/// Resolves the active App Group container dynamically so data sharing works across
/// standard Xcode builds and sideloaded builds (AltStore, SideStore, Feather, Sideloadly).
enum SharedAppGroup {
    static let defaultGroupID = "group.com.bigdaddycool74.PrayerApp"

    private static var candidateGroupIDs: [String] {
        var ids: [String] = []

        if let altGroups = Bundle.main.infoDictionary?["ALTAppGroups"] as? [String] {
            ids.append(contentsOf: altGroups)
        }

        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            let baseID: String
            if bundleID.hasSuffix(".PrayerWidgets") {
                baseID = String(bundleID.dropLast(".PrayerWidgets".count))
            } else {
                baseID = bundleID
            }
            let derived = "group.\(baseID)"
            if !ids.contains(derived) {
                ids.append(derived)
            }
        }

        if !ids.contains(defaultGroupID) {
            ids.append(defaultGroupID)
        }

        return ids
    }

    static var defaults: UserDefaults {
        for groupID in candidateGroupIDs {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) != nil,
               let suite = UserDefaults(suiteName: groupID) {
                return suite
            }
        }
        return .standard
    }
}

/// Read/write store for syncing settings and location between the app and widgets.
enum SharedPrayerStore {
    private static let snapshotKey = "shared_prayer_snapshot_v1"

    static func load() -> SharedPrayerSnapshot {
        guard let data = SharedAppGroup.defaults.data(forKey: snapshotKey),
              let decoded = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: data) else {
            return SharedPrayerSnapshot()
        }
        return decoded
    }

    static func save(_ snapshot: SharedPrayerSnapshot, reloadWidgets: Bool = true) {
        if let encoded = try? JSONEncoder().encode(snapshot) {
            SharedAppGroup.defaults.set(encoded, forKey: snapshotKey)
        }
        if reloadWidgets {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    static func update(_ mutate: (inout SharedPrayerSnapshot) -> Void, reloadWidgets: Bool = true) {
        var snapshot = load()
        let original = snapshot
        mutate(&snapshot)
        guard snapshot != original else { return }
        save(snapshot, reloadWidgets: reloadWidgets)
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

    static func hijriDateString(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = hijriCalendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMMM yyyy 'AH'"
        return formatter.string(from: date)
    }

    static func hijriDayAndMonthYear(for date: Date) -> (day: String, monthYear: String) {
        let dayFormatter = DateFormatter()
        dayFormatter.calendar = hijriCalendar
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.dateFormat = "d"

        let restFormatter = DateFormatter()
        restFormatter.calendar = hijriCalendar
        restFormatter.locale = Locale(identifier: "en_US_POSIX")
        restFormatter.dateFormat = "MMMM yyyy 'AH'"

        return (dayFormatter.string(from: date), restFormatter.string(from: date))
    }

    static func formattedTime(_ date: Date, includePeriod: Bool = true) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = includePeriod ? "h:mm a" : "h:mm"
        return formatter.string(from: date)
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
