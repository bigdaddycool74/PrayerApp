import Foundation
import Combine
import Adhan
#if canImport(UIKit)
import UIKit
#endif

/// Represents each daily obligatory prayer plus Sunrise.
enum PrayerSlot: String, CaseIterable, Identifiable {
    case fajr = "Fajr"
    case sunrise = "Sunrise"
    case dhuhr = "Dhuhr"
    case asr = "Asr"
    case maghrib = "Maghrib"
    case isha = "Isha"

    var id: String { rawValue }

    /// Only the 5 obligatory daily prayers can be checked off (Sunrise is excluded).
    var isObligatoryPrayer: Bool {
        self != .sunrise
    }

    var arabicName: String {
        switch self {
        case .fajr: return "الفجر"
        case .sunrise: return "الشروق"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        }
    }

    init?(from adhanPrayer: Prayer) {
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

/// Supported astronomical calculation authorities.
enum CalculationAuthority: String, CaseIterable, Identifiable {
    case isna = "ISNA (North America)"
    case mwl = "Muslim World League"
    case ummAlQura = "Umm al-Qura (Mecca)"
    case egyptian = "Egyptian General Authority"
    case karachi = "Univ. of Islamic Sciences, Karachi"
    case moonsighting = "Moonsighting Committee"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .isna: return "ISNA"
        case .mwl: return "MWL"
        case .ummAlQura: return "Umm al-Qura"
        case .egyptian: return "Egyptian"
        case .karachi: return "Karachi"
        case .moonsighting: return "Moonsighting"
        }
    }

    var adhanParameters: CalculationParameters {
        switch self {
        case .isna:
            return CalculationMethod.northAmerica.params
        case .mwl:
            return CalculationMethod.muslimWorldLeague.params
        case .ummAlQura:
            return CalculationMethod.ummAlQura.params
        case .egyptian:
            return CalculationMethod.egyptian.params
        case .karachi:
            return CalculationMethod.karachi.params
        case .moonsighting:
            return CalculationMethod.moonsightingCommittee.params
        }
    }
}

/// Single row item in the daily schedule list.
struct ScheduledPrayerItem: Identifiable, Equatable {
    let slot: PrayerSlot
    let time: Date
    let isCurrent: Bool
    let isNext: Bool

    var id: String { slot.id }
}

/// Single day model for the bottom 7-day weekly prayer completion tracker (M T W T F S S).
struct WeekDayTrackerItem: Identifiable, Equatable {
    let id: String
    let date: Date
    let shortDaySymbol: String
    let completedCount: Int
    let isSelected: Bool
    let isToday: Bool

    var progressFraction: Double {
        Double(completedCount) / 5.0
    }
}

/// Observable engine wrapping `Adhan` for offline prayer schedule calculations,
/// active/next prayer tracking, live countdowns, unlimited Gregorian + Hijri date navigation,
/// and daily/weekly prayer completion tracking.
@MainActor
final class PrayerManager: ObservableObject {
    // MARK: - Published State

    /// Currently inspected date in the schedule scroller (defaults to today).
    @Published var selectedDate: Date = Date() {
        didSet { recalculateSelectedDateSchedule() }
    }

    /// Selected calculation method (defaults to ISNA).
    @Published var authority: CalculationAuthority = .isna {
        didSet {
            if isInitialized {
                SharedPrayerStore.update { $0.authorityRawValue = self.authority.rawValue }
                recalculateAll()
            }
        }
    }

    /// Asr juristic method (Standard / Shafi'i vs Hanafi).
    @Published var useHanafiAsr: Bool = false {
        didSet {
            if isInitialized {
                SharedPrayerStore.update { $0.useHanafiAsr = self.useHanafiAsr }
                recalculateAll()
            }
        }
    }

    /// Hijri moon-sighting day adjustment (-2...+2 days, default 0).
    @Published var hijriDayOffset: Int = 0 {
        didSet {
            let clamped = max(-2, min(2, hijriDayOffset))
            if hijriDayOffset != clamped {
                hijriDayOffset = clamped
                return
            }
            if isInitialized {
                SharedPrayerStore.update { $0.hijriDayOffset = self.hijriDayOffset }
            }
        }
    }

    /// Master toggle for Hijri event badges on the Prayer tab and event dots in the Calendar picker.
    @Published var showHijriEventBadges: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update({ $0.showHijriEventBadges = self.showHijriEventBadges }, reloadWidgets: false)
            }
        }
    }

    @Published var showEventEid: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update({ $0.showEventEid = self.showEventEid }, reloadWidgets: false)
            }
        }
    }

    @Published var showEventArafah: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update({ $0.showEventArafah = self.showEventArafah }, reloadWidgets: false)
            }
        }
    }

    @Published var showEventRamadan: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update({ $0.showEventRamadan = self.showEventRamadan }, reloadWidgets: false)
            }
        }
    }

    @Published var showEventWhiteDays: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update({ $0.showEventWhiteDays = self.showEventWhiteDays }, reloadWidgets: false)
            }
        }
    }

    @Published var showEventMonThuFasts: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update({ $0.showEventMonThuFasts = self.showEventMonThuFasts }, reloadWidgets: false)
            }
        }
    }

    @Published var showEventNewYearAshura: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update({ $0.showEventNewYearAshura = self.showEventNewYearAshura }, reloadWidgets: false)
            }
        }
    }

    /// Display "Jumu'ah" instead of "Dhuhr" on Fridays (default true).
    @Published var showJumuahOnFridays: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update { $0.showJumuahOnFridays = self.showJumuahOnFridays }
            }
        }
    }

    /// Show Surah Al-Kahf quick shortcuts on Fridays (default true).
    @Published var showAlKahfFridayShortcut: Bool = true {
        didSet {
            if isInitialized {
                SharedPrayerStore.update({ $0.showAlKahfFridayShortcut = self.showAlKahfFridayShortcut }, reloadWidgets: false)
            }
        }
    }

    /// Schedule items for `selectedDate`.
    @Published private(set) var dailySchedule: [ScheduledPrayerItem] = []

    /// Active prayer right now (for today's live hero card).
    @Published private(set) var currentActivePrayer: PrayerSlot = .isha

    /// Next upcoming prayer right now.
    @Published private(set) var nextUpcomingPrayer: PrayerSlot = .fajr

    /// Exact timestamp of the next upcoming prayer.
    @Published private(set) var nextPrayerTimestamp: Date = Date()

    /// Today's Maghrib timestamp (drives the Iftar countdown on fasting days).
    @Published private(set) var todayMaghribTimestamp: Date = Date()

    /// Formatted countdown string (e.g., "7h 24m" or "42m 18s").
    @Published private(set) var countdownText: String = "--h --m"

    /// Progress (0.0...1.0) through the current prayer window.
    @Published private(set) var activeWindowProgress: Double = 0.5

    /// Dictionary mapping "yyyy-MM-dd" -> array of completed PrayerSlot rawValues.
    @Published private(set) var completedLog: [String: Set<String>] = [:]

    // MARK: - Private State

    private var isInitialized = false
    private var coordinates = Coordinates(latitude: 45.5017, longitude: -73.5673)
    private var timerCancellable: AnyCancellable?
    private var foregroundCancellable: AnyCancellable?
    let gregorianCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2 // Monday first (M T W T F S S)
        return cal
    }()
    let hijriCalendar: Calendar = {
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.firstWeekday = 2
        return cal
    }()

    // MARK: - Formatters

    private lazy var timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private lazy var gregorianDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.dateFormat = "EEE, MMM d, yyyy"
        return formatter
    }()

    private lazy var hijriDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = hijriCalendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMMM yyyy 'AH'"
        return formatter
    }()

    // MARK: - Initialization

    init() {
        let saved = SharedPrayerStore.load()
        self.coordinates = Coordinates(latitude: saved.latitude, longitude: saved.longitude)
        if let parsedAuthority = CalculationAuthority(rawValue: saved.authorityRawValue) {
            self.authority = parsedAuthority
        }
        self.useHanafiAsr = saved.useHanafiAsr
        self.hijriDayOffset = max(-2, min(2, saved.hijriDayOffset))
        self.showHijriEventBadges = saved.showHijriEventBadges
        self.showEventEid = saved.showEventEid
        self.showEventArafah = saved.showEventArafah
        self.showEventRamadan = saved.showEventRamadan
        self.showEventWhiteDays = saved.showEventWhiteDays
        self.showEventMonThuFasts = saved.showEventMonThuFasts
        self.showEventNewYearAshura = saved.showEventNewYearAshura
        self.showJumuahOnFridays = saved.showJumuahOnFridays
        self.showAlKahfFridayShortcut = saved.showAlKahfFridayShortcut
        self.isInitialized = true

        loadCompletionLog()
        recalculateAll()
        startLiveCountdownTimer()
        observeForegroundSync()
    }

    // MARK: - Public Methods

    func updateCoordinates(latitude: Double, longitude: Double) {
        coordinates = Coordinates(latitude: latitude, longitude: longitude)
        SharedPrayerStore.update {
            $0.latitude = latitude
            $0.longitude = longitude
        }
        recalculateAll()
    }

    /// Step forward or backward by `days` (supports unlimited past and future scrolling).
    func stepDate(byDays days: Int) {
        if let target = gregorianCalendar.date(byAdding: .day, value: days, to: selectedDate) {
            selectedDate = target
        }
    }

    /// Jump back to today's date immediately.
    func resetToToday() {
        selectedDate = Date()
    }

    /// True when `selectedDate` falls on the same calendar day as right now.
    var isViewingToday: Bool {
        gregorianCalendar.isDateInToday(selectedDate)
    }

    /// Formatted Gregorian date string (e.g., "Sat, Nov 21, 2026").
    var formattedGregorianDate: String {
        gregorianDateFormatter.string(from: selectedDate)
    }

    /// Returns `date` shifted by the user's Hijri moon-sighting offset (`hijriDayOffset`).
    func hijriAdjustedDate(for date: Date) -> Date {
        SharedPrayerCalculator.hijriAdjustedDate(for: date, dayOffset: hijriDayOffset)
    }

    /// Formatted Umm al-Qura Hijri date string for any `date` (applying `hijriDayOffset`).
    func formattedHijriDate(for date: Date) -> String {
        hijriDateFormatter.string(from: hijriAdjustedDate(for: date))
    }

    /// Formatted Umm al-Qura Hijri date string (e.g., "3 Rajab 1448 AH") with moon-sighting offset applied.
    var formattedHijriDate: String {
        formattedHijriDate(for: selectedDate)
    }

    /// Returns true if `date` (or `selectedDate`) falls on a Friday.
    func isFriday(_ date: Date? = nil) -> Bool {
        SharedPrayerCalculator.isFriday(date ?? selectedDate)
    }

    /// Localized prayer label, substituting "Jumu'ah" for Dhuhr on Fridays when enabled.
    func displayName(for slot: PrayerSlot, on date: Date? = nil) -> String {
        if slot == .dhuhr && showJumuahOnFridays && isFriday(date ?? selectedDate) {
            return "Jumu'ah"
        }
        return slot.rawValue
    }

    /// Returns true when `date` is in Ramadan or matches an enabled White Days / Mon-Thu Sunnah fast.
    func isFastingDay(_ date: Date = Date()) -> Bool {
        let adjusted = hijriAdjustedDate(for: date)
        let comps = hijriCalendar.dateComponents([.month, .day], from: adjusted)
        if comps.month == 9 {
            return true
        }
        if let event = hijriEvent(for: date),
           event.category == .whiteDays || event.category == .monThuFast {
            return true
        }
        return false
    }

    /// Returns the active Hijri event badge for `date` based on `hijriDayOffset` and enabled toggles.
    func hijriEvent(for date: Date) -> HijriEventBadge? {
        SharedPrayerCalculator.hijriEvent(
            for: date,
            dayOffset: hijriDayOffset,
            showMaster: showHijriEventBadges,
            showEid: showEventEid,
            showArafah: showEventArafah,
            showRamadan: showEventRamadan,
            showWhiteDays: showEventWhiteDays,
            showMonThuFasts: showEventMonThuFasts,
            showNewYearAshura: showEventNewYearAshura
        )
    }

    /// Formats a prayer `Date` to local short time (e.g. "5:18 AM").
    func formattedTime(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    // MARK: - Prayer Completion Tracking (5 Daily Prayers — Past & Present Only)

    func dateKey(for date: Date) -> String {
        SharedPrayerCompletionStore.dateKey(for: date)
    }

    /// Returns true only if `item.slot` is one of the 5 obligatory prayers AND its scheduled timestamp
    /// has already arrived (`item.time <= now`). Future prayers today and any future dates cannot be tracked.
    func canTrackPrayer(_ item: ScheduledPrayerItem, now: Date = Date()) -> Bool {
        guard item.slot.isObligatoryPrayer else { return false }
        return item.time <= now
    }

    func isPrayerCompleted(_ slot: PrayerSlot, on date: Date? = nil) -> Bool {
        guard slot.isObligatoryPrayer else { return false }
        let key = dateKey(for: date ?? selectedDate)
        return completedLog[key]?.contains(slot.rawValue) ?? false
    }

    func togglePrayerCompletion(_ slot: PrayerSlot, on date: Date? = nil) {
        guard slot.isObligatoryPrayer else { return }
        let targetDate = date ?? selectedDate
        let now = Date()

        // Guard against tracking any prayer whose scheduled timestamp is still in the future
        let dayItems = scheduleItems(for: targetDate)
        let eligibleSlots = Set(
            dayItems
                .filter { $0.slot.isObligatoryPrayer && $0.time <= now }
                .map { $0.slot.rawValue }
        )
        guard eligibleSlots.contains(slot.rawValue) else {
            return
        }

        let key = dateKey(for: targetDate)
        var set = (completedLog[key] ?? []).intersection(eligibleSlots)
        if set.contains(slot.rawValue) {
            set.remove(slot.rawValue)
        } else {
            set.insert(slot.rawValue)
        }
        completedLog[key] = set
        saveCompletionLog()
    }

    func completedCount(on date: Date) -> Int {
        let key = dateKey(for: date)
        guard let logged = completedLog[key], !logged.isEmpty else { return 0 }
        let now = Date()
        let eligibleSlots = Set(
            scheduleItems(for: date)
                .filter { $0.slot.isObligatoryPrayer && $0.time <= now }
                .map { $0.slot.rawValue }
        )
        return logged.intersection(eligibleSlots).count
    }

    /// Generates the 7-day tracker array (M, T, W, T, F, S, S) for the week containing `selectedDate`.
    var currentWeekTrackerItems: [WeekDayTrackerItem] {
        let symbols = ["M", "T", "W", "T", "F", "S", "S"]
        let weekday = gregorianCalendar.component(.weekday, from: selectedDate)
        // Convert Sunday=1..Saturday=7 to Monday=0..Sunday=6 offset
        let mondayOffset = (weekday + 5) % 7
        guard let mondayDate = gregorianCalendar.date(byAdding: .day, value: -mondayOffset, to: gregorianCalendar.startOfDay(for: selectedDate)) else {
            return []
        }

        return (0..<7).compactMap { index in
            guard let dayDate = gregorianCalendar.date(byAdding: .day, value: index, to: mondayDate) else {
                return nil
            }
            let key = dateKey(for: dayDate)
            return WeekDayTrackerItem(
                id: key,
                date: dayDate,
                shortDaySymbol: symbols[index],
                completedCount: completedCount(on: dayDate),
                isSelected: gregorianCalendar.isDate(dayDate, inSameDayAs: selectedDate),
                isToday: gregorianCalendar.isDateInToday(dayDate)
            )
        }
    }

    func reloadCompletionLogFromSharedStore() {
        let fresh = SharedPrayerCompletionStore.loadLog()
        if fresh != completedLog {
            completedLog = fresh
        }
    }

    private func loadCompletionLog() {
        completedLog = SharedPrayerCompletionStore.migrateLegacyIfNeeded()
    }

    private func saveCompletionLog() {
        SharedPrayerCompletionStore.saveLog(completedLog, reloadWidgets: true)
    }

    private func observeForegroundSync() {
        #if canImport(UIKit)
        foregroundCancellable = NotificationCenter.default
            .publisher(for: UIApplication.willEnterForegroundNotification)
            .merge(with: NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reloadCompletionLogFromSharedStore()
            }
        #endif
    }

    // MARK: - Calculation Core

    private func buildParameters() -> CalculationParameters {
        var params = authority.adhanParameters
        params.madhab = useHanafiAsr ? .hanafi : .shafi
        return params
    }

    private func prayerTimes(for date: Date) -> PrayerTimes? {
        let comps = gregorianCalendar.dateComponents([.year, .month, .day], from: date)
        return PrayerTimes(
            coordinates: coordinates,
            date: comps,
            calculationParameters: buildParameters()
        )
    }

    private func recalculateAll() {
        updateLiveHeroState(now: Date())
        recalculateSelectedDateSchedule()
    }

    private func recalculateSelectedDateSchedule() {
        dailySchedule = scheduleItems(for: selectedDate)
    }

    /// Normalizes a prayer timestamp to the exact start of its minute (`second = 0`)
    /// so the Hero Card, schedule list, and Live Activity never drift by 1 minute.
    func normalizedToMinute(_ date: Date) -> Date {
        let comps = gregorianCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return gregorianCalendar.date(from: comps) ?? date
    }

    /// Computes the 6 schedule items for any arbitrary `Date` (used by both the UI and `NotificationManager`).
    func scheduleItems(for date: Date) -> [ScheduledPrayerItem] {
        guard let times = prayerTimes(for: date) else { return [] }
        let isToday = gregorianCalendar.isDateInToday(date)

        let rawMap: [(PrayerSlot, Date)] = [
            (.fajr, normalizedToMinute(times.fajr)),
            (.sunrise, normalizedToMinute(times.sunrise)),
            (.dhuhr, normalizedToMinute(times.dhuhr)),
            (.asr, normalizedToMinute(times.asr)),
            (.maghrib, normalizedToMinute(times.maghrib)),
            (.isha, normalizedToMinute(times.isha))
        ]

        return rawMap.map { slot, time in
            ScheduledPrayerItem(
                slot: slot,
                time: time,
                isCurrent: isToday && (slot == currentActivePrayer),
                isNext: isToday && (slot == nextUpcomingPrayer)
            )
        }
    }

    private func updateLiveHeroState(now: Date) {
        guard let todayTimes = prayerTimes(for: now) else { return }
        todayMaghribTimestamp = normalizedToMinute(todayTimes.maghrib)

        let currentAdhan = todayTimes.currentPrayer(at: now)
        let nextAdhan = todayTimes.nextPrayer(at: now)

        if let currentAdhan, let slot = PrayerSlot(from: currentAdhan) {
            currentActivePrayer = slot
        } else {
            currentActivePrayer = .isha
        }

        var windowStart: Date = normalizedToMinute(todayTimes.isha)
        if let currentAdhan {
            windowStart = normalizedToMinute(todayTimes.time(for: currentAdhan))
        } else if let yesterday = gregorianCalendar.date(byAdding: .day, value: -1, to: now),
                  let yesterdayTimes = prayerTimes(for: yesterday) {
            windowStart = normalizedToMinute(yesterdayTimes.isha)
        }

        if let nextAdhan, let nextSlot = PrayerSlot(from: nextAdhan) {
            nextUpcomingPrayer = nextSlot
            nextPrayerTimestamp = normalizedToMinute(todayTimes.time(for: nextAdhan))
        } else if let tomorrow = gregorianCalendar.date(byAdding: .day, value: 1, to: now),
                  let tomorrowTimes = prayerTimes(for: tomorrow) {
            nextUpcomingPrayer = .fajr
            nextPrayerTimestamp = normalizedToMinute(tomorrowTimes.fajr)
        }

        let remainingSeconds = max(0, Int(nextPrayerTimestamp.timeIntervalSince(now)))
        let hours = remainingSeconds / 3600
        let minutes = (remainingSeconds % 3600) / 60
        let seconds = remainingSeconds % 60

        if hours > 0 {
            countdownText = "\(hours)h \(String(format: "%02d", minutes))m"
        } else {
            countdownText = "\(minutes)m \(String(format: "%02d", seconds))s"
        }

        let totalWindow = max(1.0, nextPrayerTimestamp.timeIntervalSince(windowStart))
        let elapsed = max(0.0, now.timeIntervalSince(windowStart))
        activeWindowProgress = min(1.0, max(0.0, elapsed / totalWindow))
    }

    private func startLiveCountdownTimer() {
        timerCancellable = Timer.publish(every: 15, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] now in
                guard let self else { return }
                self.updateLiveHeroState(now: now)
                if self.isViewingToday {
                    self.recalculateSelectedDateSchedule()
                }
            }
    }
}
