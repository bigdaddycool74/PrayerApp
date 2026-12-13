import Foundation
import SwiftUI

/// Daily fasting status for a single day (1...30) of Ramadan.
enum RamadanDayStatus: String, Codable, CaseIterable, Identifiable, Equatable {
    case unlogged
    case fasted
    case excusedQada

    var id: String { rawValue }

    var label: String {
        switch self {
        case .unlogged: return "Unlogged"
        case .fasted: return "Fasted"
        case .excusedQada: return "Missed / Excused (Qada)"
        }
    }

    var shortLabel: String {
        switch self {
        case .unlogged: return "Unlogged"
        case .fasted: return "Fasted"
        case .excusedQada: return "Qada"
        }
    }

    var systemIcon: String {
        switch self {
        case .unlogged: return "circle"
        case .fasted: return "checkmark.circle.fill"
        case .excusedQada: return "exclamationmark.circle.fill"
        }
    }
}

/// Identifies a specific Hijri year and Ramadan day (1...30).
struct RamadanDateInfo: Equatable {
    let hijriYear: Int
    let day: Int
}

/// Codable state persisted in SharedAppGroup and included in JSON backups.
struct RamadanFastState: Codable, Equatable {
    /// Mapping: Hijri year (e.g. 1448) -> [Ramadan day (1...30) : status].
    /// Only explicitly logged non-unlogged days need to be stored.
    var recordsByYear: [Int: [Int: RamadanDayStatus]] = [:]
    /// Total number of Qada fasts explicitly logged as made up.
    var qadaMadeUpCount: Int = 0
    /// Manual +/- adjustment applied to remaining Qada count.
    var qadaManualAdjustment: Int = 0
    /// Timestamp of last explicit user mutation.
    var updatedAt: Date = Date(timeIntervalSince1970: 0)

    enum CodingKeys: String, CodingKey {
        case recordsByYear
        case qadaMadeUpCount
        case qadaManualAdjustment
        case updatedAt
    }

    init(
        recordsByYear: [Int: [Int: RamadanDayStatus]] = [:],
        qadaMadeUpCount: Int = 0,
        qadaManualAdjustment: Int = 0,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        self.recordsByYear = recordsByYear
        self.qadaMadeUpCount = max(0, qadaMadeUpCount)
        self.qadaManualAdjustment = qadaManualAdjustment
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        recordsByYear = try container.decodeIfPresent([Int: [Int: RamadanDayStatus]].self, forKey: .recordsByYear) ?? [:]
        let rawMadeUp = try container.decodeIfPresent(Int.self, forKey: .qadaMadeUpCount) ?? 0
        qadaMadeUpCount = max(0, rawMadeUp)
        qadaManualAdjustment = try container.decodeIfPresent(Int.self, forKey: .qadaManualAdjustment) ?? 0
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date(timeIntervalSince1970: 0)
    }

    /// Total days marked `.excusedQada` across all recorded Hijri years.
    var totalExcusedQadaDays: Int {
        recordsByYear.values.reduce(0) { partial, yearMap in
            partial + yearMap.values.filter { $0 == .excusedQada }.count
        }
    }

    /// Remaining Qada fasts to make up (excused/missed days minus made-up fasts plus manual adjustment, clamped >= 0).
    var qadaRemainingCount: Int {
        max(0, totalExcusedQadaDays - qadaMadeUpCount + qadaManualAdjustment)
    }
}

/// SharedAppGroup persistence layer (`group.07ebc045030d1934.1`) for Ramadan fasting & Qada records.
enum RamadanFastPersistence {
    private static let fileName = "ramadan_fast_store_v1.json"
    private static let defaultsKey = "ramadan_fast_state_v1"

    static func load() -> RamadanFastState {
        var candidates: [RamadanFastState] = []

        // Channel 1: App Group Shared Container JSON file
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(fileName)
                if let data = try? Data(contentsOf: fileURL, options: .uncached),
                   let decoded = try? JSONDecoder().decode(RamadanFastState.self, from: data) {
                    candidates.append(decoded)
                }
            }
        }

        // Channel 2: App Group UserDefaults + standard fallback
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let suite = UserDefaults(suiteName: groupID),
               let data = suite.data(forKey: defaultsKey),
               let decoded = try? JSONDecoder().decode(RamadanFastState.self, from: data) {
                candidates.append(decoded)
            }
        }
        if let standardData = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode(RamadanFastState.self, from: standardData) {
            candidates.append(decoded)
        }

        if let latest = candidates.max(by: { $0.updatedAt < $1.updatedAt }) {
            return latest
        }

        return RamadanFastState()
    }

    static func save(_ state: RamadanFastState) {
        var stamped = state
        stamped.updatedAt = Date()
        guard let encoded = try? JSONEncoder().encode(stamped) else { return }

        // Channel 1: App Group Shared Container JSON file
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(fileName)
                try? encoded.write(to: fileURL, options: [.atomic])
            }
        }

        // Channel 2: App Group UserDefaults + standard fallback
        for groupID in SharedAppGroup.candidateGroupIDs {
            if let suite = UserDefaults(suiteName: groupID) {
                suite.set(encoded, forKey: defaultsKey)
                suite.synchronize()
            }
        }
        UserDefaults.standard.set(encoded, forKey: defaultsKey)
        UserDefaults.standard.synchronize()
    }
}

/// Observable store for per-Hijri-year Ramadan fasting logs (days 1...30) and Qada make-up tracking.
/// Never auto-checks or auto-marks any day on time transitions—changes occur strictly on explicit user action.
@MainActor
final class RamadanFastStore: ObservableObject {
    @Published private(set) var state: RamadanFastState

    init() {
        self.state = RamadanFastPersistence.load()
    }

    // MARK: - Hijri Ramadan Date Evaluation (Umm al-Qura + hijriDayOffset)

    static func ramadanInfo(for date: Date, hijriDayOffset: Int) -> RamadanDateInfo? {
        let adjusted = SharedPrayerCalculator.hijriAdjustedDate(for: date, dayOffset: hijriDayOffset)
        let comps = SharedPrayerCalculator.hijriCalendar.dateComponents([.year, .month, .day], from: adjusted)
        guard let year = comps.year,
              let month = comps.month,
              let day = comps.day,
              month == 9,
              (1...30).contains(day) else {
            return nil
        }
        return RamadanDateInfo(hijriYear: year, day: day)
    }

    static func currentHijriComponents(now: Date = Date(), hijriDayOffset: Int) -> (year: Int, month: Int, day: Int) {
        let adjusted = SharedPrayerCalculator.hijriAdjustedDate(for: now, dayOffset: hijriDayOffset)
        let comps = SharedPrayerCalculator.hijriCalendar.dateComponents([.year, .month, .day], from: adjusted)
        return (comps.year ?? 1448, comps.month ?? 1, comps.day ?? 1)
    }

    /// Returns true if `(hijriYear, Ramadan day)` has not yet arrived relative to `now` + `hijriDayOffset`.
    static func isFutureRamadanDay(
        hijriYear: Int,
        day: Int,
        now: Date = Date(),
        hijriDayOffset: Int
    ) -> Bool {
        let current = currentHijriComponents(now: now, hijriDayOffset: hijriDayOffset)
        if hijriYear > current.year { return true }
        if hijriYear < current.year { return false }
        if current.month < 9 { return true }
        if current.month > 9 { return false }
        return day > current.day
    }

    /// Best default Hijri year to display in the sheet when opened from Settings or outside Ramadan.
    func defaultDisplayHijriYear(referenceDate: Date = Date(), hijriDayOffset: Int) -> Int {
        if let info = Self.ramadanInfo(for: referenceDate, hijriDayOffset: hijriDayOffset) {
            return info.hijriYear
        }
        let current = Self.currentHijriComponents(now: Date(), hijriDayOffset: hijriDayOffset)
        if current.month >= 9 {
            return current.year
        }
        return current.year - 1
    }

    // MARK: - Queries

    func status(hijriYear: Int, day: Int) -> RamadanDayStatus {
        guard (1...30).contains(day) else { return .unlogged }
        return state.recordsByYear[hijriYear]?[day] ?? .unlogged
    }

    func fastedCount(for hijriYear: Int) -> Int {
        state.recordsByYear[hijriYear]?.values.filter { $0 == .fasted }.count ?? 0
    }

    func excusedQadaCount(for hijriYear: Int) -> Int {
        state.recordsByYear[hijriYear]?.values.filter { $0 == .excusedQada }.count ?? 0
    }

    func daysRemainingCount(for hijriYear: Int) -> Int {
        let logged = fastedCount(for: hijriYear) + excusedQadaCount(for: hijriYear)
        return max(0, 30 - logged)
    }

    var totalExcusedQadaDays: Int {
        state.totalExcusedQadaDays
    }

    var qadaMadeUpCount: Int {
        state.qadaMadeUpCount
    }

    var qadaRemainingCount: Int {
        state.qadaRemainingCount
    }

    // MARK: - Explicit User Mutations

    /// Explicitly sets a Ramadan day's fasting status. Future unarrived days are blocked.
    func setStatus(
        _ newStatus: RamadanDayStatus,
        hijriYear: Int,
        day: Int,
        hijriDayOffset: Int,
        now: Date = Date()
    ) {
        guard (1...30).contains(day) else { return }
        guard !Self.isFutureRamadanDay(hijriYear: hijriYear, day: day, now: now, hijriDayOffset: hijriDayOffset) else {
            return
        }

        var yearMap = state.recordsByYear[hijriYear] ?? [:]
        if newStatus == .unlogged {
            yearMap.removeValue(forKey: day)
        } else {
            yearMap[day] = newStatus
        }

        if yearMap.isEmpty {
            state.recordsByYear.removeValue(forKey: hijriYear)
        } else {
            state.recordsByYear[hijriYear] = yearMap
        }
        persist()
    }

    /// Logs one completed Qada make-up fast (decrements `qadaRemainingCount` by 1 when > 0).
    func logQadaMadeUp() {
        guard state.qadaRemainingCount > 0 else { return }
        state.qadaMadeUpCount += 1
        persist()
    }

    /// Manually adjusts remaining Qada count by `delta` (+1 or -1).
    func adjustQada(by delta: Int) {
        guard delta != 0 else { return }
        let rawRemaining = state.totalExcusedQadaDays - state.qadaMadeUpCount + state.qadaManualAdjustment
        if delta < 0 {
            guard state.qadaRemainingCount > 0 else { return }
            let target = max(0, state.qadaRemainingCount + delta)
            state.qadaManualAdjustment = target - (state.totalExcusedQadaDays - state.qadaMadeUpCount)
        } else {
            let base = max(0, rawRemaining)
            let target = base + delta
            state.qadaManualAdjustment = target - (state.totalExcusedQadaDays - state.qadaMadeUpCount)
        }
        persist()
    }

    func reloadFromSharedStore() {
        let fresh = RamadanFastPersistence.load()
        if fresh != state {
            state = fresh
        }
    }

    func restoreFromBackup(_ restored: RamadanFastState) {
        state = restored
        persist()
    }

    private func persist() {
        state.updatedAt = Date()
        RamadanFastPersistence.save(state)
    }
}
