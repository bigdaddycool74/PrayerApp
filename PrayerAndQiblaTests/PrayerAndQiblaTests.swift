import XCTest
@testable import PrayerAndQibla

final class PrayerAndQiblaTests: XCTestCase {

    // MARK: - Helpers

    private func hijriDate(year: Int, month: Int, day: Int) -> Date {
        let comps = DateComponents(year: year, month: month, day: day, hour: 12)
        return SharedPrayerCalculator.hijriCalendar.date(from: comps)!
    }

    private func event(
        on date: Date,
        dayOffset: Int = 0,
        showMaster: Bool = true,
        showEid: Bool = true,
        showArafah: Bool = true,
        showRamadan: Bool = true,
        showWhiteDays: Bool = true,
        showMonThuFasts: Bool = true,
        showNewYearAshura: Bool = true
    ) -> HijriEventBadge? {
        SharedPrayerCalculator.hijriEvent(
            for: date,
            dayOffset: dayOffset,
            showMaster: showMaster,
            showEid: showEid,
            showArafah: showArafah,
            showRamadan: showRamadan,
            showWhiteDays: showWhiteDays,
            showMonThuFasts: showMonThuFasts,
            showNewYearAshura: showNewYearAshura
        )
    }

    // MARK: - Quran Arabic & Diacritic Search Normalization

    func testNormalizedSearchTextStripsTashkeelAndUnifiesArabicVariants() {
        // Fatiha title from quran_data.json includes tashkeel, Alef Wasla (ٱ), and Teh Marbuta (ة)
        XCTAssertEqual(QuranManager.normalizedSearchText("سُورَةُ ٱلْفَاتِحَةِ"), "سوره الفاتحه")
        XCTAssertEqual(QuranManager.normalizedSearchText("الفاتحة"), "الفاتحه")

        // Alef variants (أ / إ / آ / ٱ → ا)
        XCTAssertEqual(QuranManager.normalizedSearchText("آل عمران"), "ال عمران")
        XCTAssertEqual(QuranManager.normalizedSearchText("إبراهيم"), "ابراهيم")
        XCTAssertEqual(QuranManager.normalizedSearchText("الأنعام"), "الانعام")

        // Alif Maqsura (ى → ي)
        XCTAssertEqual(QuranManager.normalizedSearchText("الأعلى"), "الاعلي")
        XCTAssertEqual(QuranManager.normalizedSearchText("طه"), "طه")

        // Tatweel and whitespace trimming
        XCTAssertEqual(QuranManager.normalizedSearchText("  الكـهـف  "), "الكهف")

        // English case & diacritic folding
        XCTAssertEqual(QuranManager.normalizedSearchText("  Al-Fātiḥah  "), "al-fatihah")
    }

    // MARK: - Hijri Events & Offset Alignment

    func testHijriEventsRecognizeMajorDatesAndRespectOffset() {
        let ramadanDay1 = hijriDate(year: 1448, month: 9, day: 1)
        XCTAssertEqual(event(on: ramadanDay1)?.title, "Ramadan Begins")
        XCTAssertEqual(event(on: ramadanDay1)?.category, .ramadan)

        // One day before Ramadan with +1 day offset should also resolve to Ramadan Begins
        let eveOfRamadan = SharedPrayerCalculator.gregorianCalendar.date(byAdding: .day, value: -1, to: ramadanDay1)!
        XCTAssertEqual(event(on: eveOfRamadan, dayOffset: 1)?.title, "Ramadan Begins")

        let eidAlFitr = hijriDate(year: 1448, month: 10, day: 1)
        XCTAssertEqual(event(on: eidAlFitr)?.title, "Eid al-Fitr")
        XCTAssertEqual(event(on: eidAlFitr)?.category, .eid)

        let arafah = hijriDate(year: 1448, month: 12, day: 9)
        XCTAssertEqual(event(on: arafah)?.title, "Day of Arafah")
        XCTAssertEqual(event(on: arafah)?.category, .arafah)

        let eidAlAdha = hijriDate(year: 1448, month: 12, day: 10)
        XCTAssertEqual(event(on: eidAlAdha)?.title, "Eid al-Adha")

        let tashreeq = hijriDate(year: 1448, month: 12, day: 12)
        XCTAssertEqual(event(on: tashreeq)?.title, "Days of Tashreeq")

        let ashura = hijriDate(year: 1449, month: 1, day: 10)
        XCTAssertEqual(event(on: ashura)?.title, "Day of Ashura")

        // White days suppressed during Ramadan
        let ramadan14 = hijriDate(year: 1448, month: 9, day: 14)
        XCTAssertNil(event(on: ramadan14, showRamadan: false, showMonThuFasts: false))

        // White days shown outside Ramadan
        let shawwal14 = hijriDate(year: 1448, month: 10, day: 14)
        XCTAssertEqual(event(on: shawwal14, showMonThuFasts: false)?.title, "White Days")

        // Master toggle off disables all badges
        XCTAssertNil(event(on: eidAlFitr, showMaster: false))
    }

    // MARK: - Prayer Completion Normalization & Future Gating

    func testCanonicalSlotRawValueAcceptsOnlyObligatoryPrayers() {
        XCTAssertEqual(SharedPrayerCompletionStore.canonicalSlotRawValue("fajr"), "Fajr")
        XCTAssertEqual(SharedPrayerCompletionStore.canonicalSlotRawValue("  DHUHR "), "Dhuhr")
        XCTAssertEqual(SharedPrayerCompletionStore.canonicalSlotRawValue("Asr"), "Asr")
        XCTAssertEqual(SharedPrayerCompletionStore.canonicalSlotRawValue("maghrib"), "Maghrib")
        XCTAssertEqual(SharedPrayerCompletionStore.canonicalSlotRawValue("ISHA"), "Isha")
        XCTAssertNil(SharedPrayerCompletionStore.canonicalSlotRawValue("Sunrise"))
        XCTAssertNil(SharedPrayerCompletionStore.canonicalSlotRawValue("unknown"))
    }

    func testToggleRejectsDisallowedFutureSlots() {
        let testDate = Date(timeIntervalSince1970: 1_800_000_000)
        let allowed: Set<String> = ["Fajr"]
        // Attempting to toggle a prayer not in allowedSlots must return false
        let toggled = SharedPrayerCompletionStore.toggle(
            slotRawValue: "Isha",
            for: testDate,
            allowedSlots: allowed,
            reloadWidgets: false
        )
        XCTAssertFalse(toggled)
    }

    // MARK: - Ramadan Fasting & Qada Math

    @MainActor
    func testRamadanFutureDayAndQadaRemainingClamping() {
        let ramadanDay10 = hijriDate(year: 1448, month: 9, day: 10)
        XCTAssertFalse(RamadanFastStore.isFutureRamadanDay(hijriYear: 1448, day: 10, now: ramadanDay10, hijriDayOffset: 0))
        XCTAssertFalse(RamadanFastStore.isFutureRamadanDay(hijriYear: 1448, day: 9, now: ramadanDay10, hijriDayOffset: 0))
        XCTAssertTrue(RamadanFastStore.isFutureRamadanDay(hijriYear: 1448, day: 11, now: ramadanDay10, hijriDayOffset: 0))
        // With +1 day offset, "now" is Ramadan 11 so day 11 is no longer in the future
        XCTAssertFalse(RamadanFastStore.isFutureRamadanDay(hijriYear: 1448, day: 11, now: ramadanDay10, hijriDayOffset: 1))

        // Qada remaining count is excused - madeUp + adjustment, clamped >= 0
        let state = RamadanFastState(
            recordsByYear: [1448: [1: .fasted, 2: .excusedQada, 3: .excusedQada, 4: .excusedQada]],
            qadaMadeUpCount: 1,
            qadaManualAdjustment: 0
        )
        XCTAssertEqual(state.totalExcusedQadaDays, 3)
        XCTAssertEqual(state.qadaRemainingCount, 2)

        let overPaid = RamadanFastState(
            recordsByYear: [1448: [1: .excusedQada]],
            qadaMadeUpCount: 5,
            qadaManualAdjustment: 0
        )
        XCTAssertEqual(overPaid.qadaRemainingCount, 0)
    }
}
