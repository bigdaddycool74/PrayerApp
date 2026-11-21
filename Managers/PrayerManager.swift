import Foundation
import Combine
import Adhan

/// Represents each daily obligatory prayer plus Sunrise.
enum PrayerSlot: String, CaseIterable, Identifiable {
    case fajr = "Fajr"
    case sunrise = "Sunrise"
    case dhuhr = "Dhuhr"
    case asr = "Asr"
    case maghrib = "Maghrib"
    case isha = "Isha"

    var id: String { rawValue }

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

/// Observable engine wrapping `Adhan` for offline prayer schedule calculations,
/// active/next prayer tracking, live countdowns, and unlimited Gregorian + Hijri date navigation.
@MainActor
final class PrayerManager: ObservableObject {
    // MARK: - Published State

    /// Currently inspected date in the schedule scroller (defaults to today).
    @Published var selectedDate: Date = Date() {
        didSet { recalculateSelectedDateSchedule() }
    }

    /// Selected calculation method (defaults to ISNA).
    @Published var authority: CalculationAuthority = .isna {
        didSet { recalculateAll() }
    }

    /// Asr juristic method (Standard / Shafi'i vs Hanafi).
    @Published var useHanafiAsr: Bool = false {
        didSet { recalculateAll() }
    }

    /// Schedule items for `selectedDate`.
    @Published private(set) var dailySchedule: [ScheduledPrayerItem] = []

    /// Active prayer right now (for today's live hero card).
    @Published private(set) var currentActivePrayer: PrayerSlot = .isha

    /// Next upcoming prayer right now.
    @Published private(set) var nextUpcomingPrayer: PrayerSlot = .fajr

    /// Exact timestamp of the next upcoming prayer.
    @Published private(set) var nextPrayerTimestamp: Date = Date()

    /// Formatted countdown string (e.g., "7h 24m" or "42m 18s").
    @Published private(set) var countdownText: String = "--h --m"

    /// Progress (0.0...1.0) through the current prayer window.
    @Published private(set) var activeWindowProgress: Double = 0.5

    // MARK: - Private State

    private var coordinates = Coordinates(latitude: 45.5017, longitude: -73.5673)
    private var timerCancellable: AnyCancellable?
    private let gregorianCalendar = Calendar(identifier: .gregorian)
    private let hijriCalendar = Calendar(identifier: .islamicUmmAlQura)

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
        recalculateAll()
        startLiveCountdownTimer()
    }

    // MARK: - Public Methods

    func updateCoordinates(latitude: Double, longitude: Double) {
        coordinates = Coordinates(latitude: latitude, longitude: longitude)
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

    /// Formatted Gregorian date string (e.g., "Thu, Nov 12, 2026").
    var formattedGregorianDate: String {
        gregorianDateFormatter.string(from: selectedDate)
    }

    /// Formatted Umm al-Qura Hijri date string (e.g., "2 Jumada al-Thani 1448 AH").
    var formattedHijriDate: String {
        hijriDateFormatter.string(from: selectedDate)
    }

    /// Formats a prayer `Date` to local short time (e.g. "5:18 AM").
    func formattedTime(_ date: Date) -> String {
        timeFormatter.string(from: date)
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
        guard let times = prayerTimes(for: selectedDate) else { return }
        let viewingToday = isViewingToday

        let rawMap: [(PrayerSlot, Date)] = [
            (.fajr, times.fajr),
            (.sunrise, times.sunrise),
            (.dhuhr, times.dhuhr),
            (.asr, times.asr),
            (.maghrib, times.maghrib),
            (.isha, times.isha)
        ]

        dailySchedule = rawMap.map { slot, time in
            ScheduledPrayerItem(
                slot: slot,
                time: time,
                isCurrent: viewingToday && (slot == currentActivePrayer),
                isNext: viewingToday && (slot == nextUpcomingPrayer)
            )
        }
    }

    private func updateLiveHeroState(now: Date) {
        guard let todayTimes = prayerTimes(for: now) else { return }

        let currentAdhan = todayTimes.currentPrayer(at: now)
        let nextAdhan = todayTimes.nextPrayer(at: now)

        // Determine current active prayer (if before Fajr today, yesterday's Isha is still active)
        if let currentAdhan, let slot = PrayerSlot(from: currentAdhan) {
            currentActivePrayer = slot
        } else {
            currentActivePrayer = .isha
        }

        // Determine next prayer and its exact timestamp (if after Isha today, tomorrow's Fajr is next)
        var windowStart: Date = todayTimes.isha
        if let currentAdhan {
            windowStart = todayTimes.time(for: currentAdhan)
        } else if let yesterday = gregorianCalendar.date(byAdding: .day, value: -1, to: now),
                  let yesterdayTimes = prayerTimes(for: yesterday) {
            windowStart = yesterdayTimes.isha
        }

        if let nextAdhan, let nextSlot = PrayerSlot(from: nextAdhan) {
            nextUpcomingPrayer = nextSlot
            nextPrayerTimestamp = todayTimes.time(for: nextAdhan)
        } else if let tomorrow = gregorianCalendar.date(byAdding: .day, value: 1, to: now),
                  let tomorrowTimes = prayerTimes(for: tomorrow) {
            nextUpcomingPrayer = .fajr
            nextPrayerTimestamp = tomorrowTimes.fajr
        }

        // Compute remaining hours & minutes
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
