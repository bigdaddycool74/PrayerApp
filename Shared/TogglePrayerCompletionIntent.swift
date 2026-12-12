import AppIntents
import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// iOS 17+ interactive AppIntent that toggles today's completion state for any obligatory prayer
/// directly from the Home Screen Check-In widgets and syncs with the main Prayer tab via SharedAppGroup.
struct TogglePrayerCompletionIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Prayer Completion"
    static var description = IntentDescription("Marks a daily prayer as completed or incomplete for today.")

    /// Prayer identifier: "fajr", "dhuhr", "asr", "maghrib", or "isha" (case-insensitive).
    @Parameter(title: "Prayer")
    var prayerKey: String

    init() {
        self.prayerKey = "fajr"
    }

    init(prayer: WidgetPrayerSlot) {
        self.prayerKey = prayer.rawValue.lowercased()
    }

    init(prayerKey: String) {
        self.prayerKey = prayerKey.lowercased()
    }

    func perform() async throws -> some IntentResult {
        guard let slot = Self.resolveObligatorySlot(from: prayerKey) else {
            return .result()
        }

        let now = Date()
        let snapshot = SharedPrayerStore.load()
        guard let todayTimes = SharedPrayerCalculator.prayerTimes(for: now, snapshot: snapshot) else {
            return .result()
        }

        let obligatoryTimes: [(WidgetPrayerSlot, Date)] = [
            (.fajr, todayTimes.fajr),
            (.dhuhr, todayTimes.dhuhr),
            (.asr, todayTimes.asr),
            (.maghrib, todayTimes.maghrib),
            (.isha, todayTimes.isha)
        ]

        let eligibleSlots = Set(
            obligatoryTimes
                .filter { $0.1 <= now }
                .map { $0.0.rawValue }
        )

        guard eligibleSlots.contains(slot.rawValue) else {
            return .result()
        }

        SharedPrayerCompletionStore.toggle(
            slotRawValue: slot.rawValue,
            for: now,
            allowedSlots: eligibleSlots,
            reloadWidgets: true
        )

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "PrayerCheckInSmallWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "PrayerCheckInMediumWidget")
        #endif

        return .result()
    }

    private static func resolveObligatorySlot(from key: String) -> WidgetPrayerSlot? {
        switch key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "fajr": return .fajr
        case "dhuhr": return .dhuhr
        case "asr": return .asr
        case "maghrib": return .maghrib
        case "isha": return .isha
        default: return nil
        }
    }
}
