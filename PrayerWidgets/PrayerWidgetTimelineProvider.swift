import WidgetKit
import SwiftUI
import Adhan

struct PrayerWidgetEntry: TimelineEntry {
    let date: Date
    let cityName: String
    let hijriDateText: String
    let hijriDay: String
    let hijriMonthYear: String
    let rows: [WidgetPrayerRow]
    let currentPrayer: WidgetPrayerSlot
    let nextPrayer: WidgetPrayerSlot
    let nextPrayerTime: Date
    let sunriseTime: Date
    /// Start of the currently active prayer window (drives the lock-screen progress ring).
    let currentWindowStart: Date
    /// Completed obligatory prayer rawValues (e.g. "Fajr", "Dhuhr") for `date`.
    let completedToday: Set<String>
    let showJumuahOnFridays: Bool
    let appearanceModeRawValue: String
    let accentThemeRawValue: String
}

struct PrayerWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerWidgetEntry {
        let now = Date()
        return makeEntry(for: now, generatedAt: now, snapshot: SharedPrayerStore.load())
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerWidgetEntry) -> Void) {
        let now = Date()
        let snapshot = SharedPrayerStore.load()
        completion(makeEntry(for: now, generatedAt: now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerWidgetEntry>) -> Void) {
        let now = Date()
        let snapshot = SharedPrayerStore.load()
        let calendar = SharedPrayerCalculator.gregorianCalendar

        var transitionDates: [Date] = [now]

        if let todayTimes = SharedPrayerCalculator.prayerTimes(for: now, snapshot: snapshot) {
            let todayMarks = [
                todayTimes.fajr,
                todayTimes.sunrise,
                todayTimes.dhuhr,
                todayTimes.asr,
                todayTimes.maghrib,
                todayTimes.isha
            ]
            for mark in todayMarks where mark > now {
                transitionDates.append(mark)
            }
        }

        // Roll over cleanly right after midnight and cover tomorrow's schedule as well
        let startOfToday = calendar.startOfDay(for: now)
        if let tomorrowStart = calendar.date(byAdding: .day, value: 1, to: startOfToday) {
            let midnightMark = tomorrowStart.addingTimeInterval(2)
            if midnightMark > now {
                transitionDates.append(midnightMark)
            }
            if let tomorrowTimes = SharedPrayerCalculator.prayerTimes(for: tomorrowStart, snapshot: snapshot) {
                let tomorrowMarks = [
                    tomorrowTimes.fajr,
                    tomorrowTimes.sunrise,
                    tomorrowTimes.dhuhr,
                    tomorrowTimes.asr,
                    tomorrowTimes.maghrib,
                    tomorrowTimes.isha
                ]
                for mark in tomorrowMarks where mark > now {
                    transitionDates.append(mark)
                }
            }
        }

        // Sort and deduplicate transition timestamps
        let sortedDates = Array(Set(transitionDates)).sorted()
        let entries = sortedDates.map { makeEntry(for: $0, generatedAt: now, snapshot: snapshot) }

        // Ask WidgetKit to refresh after midnight / next day's Fajr
        let fallbackRefresh = calendar.date(byAdding: .hour, value: 6, to: now) ?? now.addingTimeInterval(21_600)
        let refreshDate = sortedDates.last ?? fallbackRefresh
        completion(Timeline(entries: entries, policy: .after(max(fallbackRefresh, refreshDate))))
    }

    private func makeEntry(for date: Date, generatedAt: Date, snapshot: SharedPrayerSnapshot) -> PrayerWidgetEntry {
        let calendar = SharedPrayerCalculator.gregorianCalendar
        let hijriFull = SharedPrayerCalculator.hijriDateString(for: date, dayOffset: snapshot.hijriDayOffset)
        let hijriParts = SharedPrayerCalculator.hijriDayAndMonthYear(for: date, dayOffset: snapshot.hijriDayOffset)
        let rawCompletedSet = SharedPrayerCompletionStore.completedSlots(for: date)

        guard let todayTimes = SharedPrayerCalculator.prayerTimes(for: date, snapshot: snapshot) else {
            let fallbackNext = date.addingTimeInterval(3600)
            return PrayerWidgetEntry(
                date: date,
                cityName: snapshot.cityName,
                hijriDateText: hijriFull,
                hijriDay: hijriParts.day,
                hijriMonthYear: hijriParts.monthYear,
                rows: [],
                currentPrayer: .isha,
                nextPrayer: .fajr,
                nextPrayerTime: fallbackNext,
                sunriseTime: date,
                currentWindowStart: date.addingTimeInterval(-3600),
                completedToday: [],
                showJumuahOnFridays: snapshot.showJumuahOnFridays,
                appearanceModeRawValue: snapshot.appearanceModeRawValue,
                accentThemeRawValue: snapshot.accentThemeRawValue
            )
        }

        let currentSlot: WidgetPrayerSlot
        if let currentAdhan = todayTimes.currentPrayer(at: date),
           let mapped = WidgetPrayerSlot(adhanPrayer: currentAdhan) {
            currentSlot = mapped
        } else {
            currentSlot = .isha
        }

        var nextSlot: WidgetPrayerSlot = .fajr
        var nextTime: Date = date.addingTimeInterval(3600)

        if let nextAdhan = todayTimes.nextPrayer(at: date),
           let mapped = WidgetPrayerSlot(adhanPrayer: nextAdhan) {
            nextSlot = mapped
            nextTime = todayTimes.time(for: nextAdhan)
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: date),
                  let tomorrowTimes = SharedPrayerCalculator.prayerTimes(for: tomorrow, snapshot: snapshot) {
            nextSlot = .fajr
            nextTime = tomorrowTimes.fajr
        }

        // Guard against zero or negative interval for SwiftUI countdown timer
        if nextTime <= date {
            nextTime = date.addingTimeInterval(60)
        }

        let rawMap: [(WidgetPrayerSlot, Date)] = [
            (.fajr, todayTimes.fajr),
            (.sunrise, todayTimes.sunrise),
            (.dhuhr, todayTimes.dhuhr),
            (.asr, todayTimes.asr),
            (.maghrib, todayTimes.maghrib),
            (.isha, todayTimes.isha)
        ]

        // Only reflect obligatory prayers that had already arrived by the time this timeline was generated.
        // This guarantees a pre-scheduled NOW transition entry can never auto-reveal a future completion.
        let effectiveCutoff = min(date, generatedAt)
        let eligibleSlotNames = Set(
            rawMap
                .filter { $0.0.isObligatory && $0.1 <= effectiveCutoff }
                .map { $0.0.rawValue }
        )
        let completedSet = rawCompletedSet.intersection(eligibleSlotNames)

        let rows = rawMap.map { slot, time in
            WidgetPrayerRow(
                slot: slot,
                time: time,
                isCurrent: slot == currentSlot,
                isNext: slot == nextSlot
            )
        }

        var windowStart = rows.first(where: { $0.isCurrent })?.time ?? date.addingTimeInterval(-3600)
        if windowStart > date {
            // Current window is last night's Isha
            windowStart = calendar.date(byAdding: .day, value: -1, to: windowStart) ?? date.addingTimeInterval(-3600)
        }

        return PrayerWidgetEntry(
            date: date,
            cityName: snapshot.cityName,
            hijriDateText: hijriFull,
            hijriDay: hijriParts.day,
            hijriMonthYear: hijriParts.monthYear,
            rows: rows,
            currentPrayer: currentSlot,
            nextPrayer: nextSlot,
            nextPrayerTime: nextTime,
            sunriseTime: todayTimes.sunrise,
            currentWindowStart: windowStart,
            completedToday: completedSet,
            showJumuahOnFridays: snapshot.showJumuahOnFridays,
            appearanceModeRawValue: snapshot.appearanceModeRawValue,
            accentThemeRawValue: snapshot.accentThemeRawValue
        )
    }
}
