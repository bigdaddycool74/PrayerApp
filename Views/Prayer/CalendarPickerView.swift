import SwiftUI

enum CalendarDisplaySystem: String, CaseIterable, Identifiable {
    case western = "Western"
    case hijri = "Hijri"

    var id: String { rawValue }
}

struct CalendarPickerView: View {
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var ramadanFastStore: RamadanFastStore
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.dismiss) private var dismiss

    @State private var calendarSystem: CalendarDisplaySystem = .western
    /// Offset in months from the month of `prayerManager.selectedDate` (0 = current month).
    @State private var monthOffset: Int = 0
    @State private var verticalDragOffset: CGFloat = 0
    @State private var slideDirection: Int = 1 // 1 = up (next month), -1 = down (prev month)

    private let weekdayHeaders = ["M", "T", "W", "T", "F", "S", "S"]

    private var activeCalendar: Calendar {
        switch calendarSystem {
        case .western:
            return prayerManager.gregorianCalendar
        case .hijri:
            return prayerManager.hijriCalendar
        }
    }

    var body: some View {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        ZStack {
            bg.ignoresSafeArea()

            VStack(spacing: 18) {
                // Top Modal Header: Exit Button, Title, Today Reset
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                            Text("Exit")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(primaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(card, in: Capsule())
                        .overlay(Capsule().stroke(border, lineWidth: 1))
                    }

                    Spacer()

                    Text("Select Date")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(primaryText)

                    Spacer()

                    Button {
                        prayerManager.resetToToday()
                        dismiss()
                    } label: {
                        Text("Today")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(accent, in: Capsule())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)

                // Calendar System Switcher: Western vs Hijri
                HStack(spacing: 8) {
                    ForEach(CalendarDisplaySystem.allCases) { mode in
                        let isSelected = calendarSystem == mode
                        Button {
                            withAnimation(.snappy(duration: 0.24)) {
                                calendarSystem = mode
                                monthOffset = 0
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: mode == .western ? "calendar" : "moon.stars.fill")
                                    .font(.caption.weight(.semibold))
                                Text(mode == .western ? "Western Calendar" : "Hijri Calendar")
                                    .font(.caption.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .foregroundStyle(isSelected ? .black : primaryText)
                            .background(
                                isSelected ? accent : card,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(isSelected ? .clear : border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)

                // Weekday Column Headers (M T W T F S S)
                HStack(spacing: 0) {
                    ForEach(Array(weekdayHeaders.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(secondaryText)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 28)

                // Single Active Month View (Swipe Up / Down to Step Through Months)
                if let monthStart = monthStartDate(forOffset: monthOffset) {
                    singleMonthCard(
                        for: monthStart,
                        isDark: isDark,
                        card: card,
                        primaryText: primaryText,
                        secondaryText: secondaryText,
                        border: border,
                        accent: accent
                    )
                    .id("\(calendarSystem.rawValue)-\(monthOffset)")
                    .offset(y: verticalDragOffset)
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: slideDirection > 0 ? .bottom : .top).combined(with: .opacity),
                            removal: .move(edge: slideDirection > 0 ? .top : .bottom).combined(with: .opacity)
                        )
                    )
                    .padding(.horizontal, 20)
                    .gesture(
                        DragGesture(minimumDistance: 16)
                            .onChanged { value in
                                verticalDragOffset = value.translation.height * 0.45
                            }
                            .onEnded { value in
                                if value.translation.height < -40 {
                                    stepMonth(by: 1)
                                } else if value.translation.height > 40 {
                                    stepMonth(by: -1)
                                } else {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        verticalDragOffset = 0
                                    }
                                }
                            }
                    )
                }

                // Compact single-line legend for date indicator dots
                HStack(spacing: 10) {
                    calendarLegendDot(color: Color(red: 0.831, green: 0.686, blue: 0.216), label: "Ramadan", textColor: secondaryText)
                    calendarLegendDot(color: Color(red: 0.063, green: 0.725, blue: 0.506), label: "Fasted / Eid", textColor: secondaryText)
                    calendarLegendDot(color: Color(red: 0.961, green: 0.620, blue: 0.043), label: "Qada", textColor: secondaryText)
                    calendarLegendDot(color: Color(red: 0.220, green: 0.741, blue: 0.973), label: "Sunnah", textColor: secondaryText)
                }
                .padding(.horizontal, 20)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

                // Subtle hint for vertical month swiping
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.and.down")
                        .font(.caption2)
                    Text("Use < / > or swipe up/down to browse months")
                        .font(.caption2)
                }
                .foregroundStyle(secondaryText.opacity(0.75))

                Spacer(minLength: 0)
            }
        }
        .sensoryFeedback(.selection, trigger: monthOffset)
    }

    private func stepMonth(by delta: Int) {
        slideDirection = delta
        withAnimation(.snappy(duration: 0.28)) {
            verticalDragOffset = 0
            monthOffset += delta
        }
    }

    // MARK: - Single Month Card Rendering

    private func singleMonthCard(
        for monthStart: Date,
        isDark: Bool,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let days = generateDaysInMonth(for: monthStart)
        let leadingEmptySlots = leadingWeekdayOffset(for: monthStart)

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(primaryMonthTitle(for: monthStart))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(primaryText)

                    Text(secondaryMonthSubtitle(for: monthStart))
                        .font(.caption)
                        .foregroundStyle(secondaryText)
                }

                Spacer()

                // < / > Month Stepper Buttons
                HStack(spacing: 8) {
                    Button {
                        stepMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(primaryText)
                            .frame(width: 34, height: 34)
                            .background(primaryText.opacity(0.06), in: Circle())
                    }
                    .accessibilityLabel("Previous Month")

                    Button {
                        stepMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(primaryText)
                            .frame(width: 34, height: 34)
                            .background(primaryText.opacity(0.06), in: Circle())
                    }
                    .accessibilityLabel("Next Month")
                }
            }
            .padding(.horizontal, 4)

            let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(0..<leadingEmptySlots, id: \.self) { _ in
                    Color.clear
                        .frame(height: 48)
                }

                ForEach(days, id: \.self) { dayDate in
                    dayCell(
                        for: dayDate,
                        isDark: isDark,
                        primaryText: primaryText,
                        secondaryText: secondaryText,
                        accent: accent
                    )
                }
            }
        }
        .padding(18)
        .background(card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }

    private func dayCell(
        for gridDate: Date,
        isDark: Bool,
        primaryText: Color,
        secondaryText: Color,
        accent: Color
    ) -> some View {
        // Resolve the real Gregorian date represented by this cell (accounting for hijriDayOffset in Hijri mode)
        let realDate: Date = {
            if calendarSystem == .hijri && prayerManager.hijriDayOffset != 0 {
                return prayerManager.gregorianCalendar.date(
                    byAdding: .day,
                    value: -prayerManager.hijriDayOffset,
                    to: gridDate
                ) ?? gridDate
            }
            return gridDate
        }()

        let isSelected = prayerManager.gregorianCalendar.isDate(realDate, inSameDayAs: prayerManager.selectedDate)
        let isToday = prayerManager.gregorianCalendar.isDateInToday(realDate)
        let adjustedHijriDate = prayerManager.hijriAdjustedDate(for: realDate)

        let primaryDayNum: Int = (calendarSystem == .western)
            ? prayerManager.gregorianCalendar.component(.day, from: realDate)
            : prayerManager.hijriCalendar.component(.day, from: adjustedHijriDate)
        let secondaryDayNum: Int = (calendarSystem == .western)
            ? prayerManager.hijriCalendar.component(.day, from: adjustedHijriDate)
            : prayerManager.gregorianCalendar.component(.day, from: realDate)

        let event = prayerManager.hijriEvent(for: realDate)
        let ramadanInfo = RamadanFastStore.ramadanInfo(
            for: realDate,
            hijriDayOffset: prayerManager.hijriDayOffset
        )
        let ramadanStatus: RamadanDayStatus = {
            guard let info = ramadanInfo else { return .unlogged }
            return ramadanFastStore.status(hijriYear: info.hijriYear, day: info.day)
        }()

        return Button {
            withAnimation(.snappy(duration: 0.22)) {
                prayerManager.selectedDate = realDate
            }
            dismiss()
        } label: {
            VStack(spacing: 1.5) {
                Text("\(primaryDayNum)")
                    .font(.subheadline.weight(isSelected || isToday ? .bold : .medium))
                    .foregroundStyle(
                        isSelected ? .black :
                        isToday ? accent : primaryText
                    )

                Text("\(secondaryDayNum)")
                    .font(.system(size: 9, weight: .regular))
                    .foregroundStyle(
                        isSelected ? .black.opacity(0.75) : secondaryText.opacity(0.7)
                    )

                // Subtle 4pt status/event indicator dot directly beneath secondary date number
                Group {
                    if ramadanStatus == .fasted {
                        Circle()
                            .fill(
                                isSelected
                                    ? Color.black.opacity(0.70)
                                    : Color(red: 0.063, green: 0.725, blue: 0.506) // Emerald #10B981
                            )
                    } else if ramadanStatus == .excusedQada {
                        Circle()
                            .fill(
                                isSelected
                                    ? Color.black.opacity(0.70)
                                    : Color(red: 0.961, green: 0.620, blue: 0.043) // Amber #F59E0B
                            )
                    } else if let event {
                        if event.category == .eid {
                            Circle()
                                .fill(
                                    isSelected
                                        ? AnyShapeStyle(Color.black.opacity(0.65))
                                        : AnyShapeStyle(
                                            LinearGradient(
                                                colors: [event.category.primaryColor, event.category.secondaryColor],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                )
                        } else {
                            Circle()
                                .fill(
                                    isSelected
                                        ? Color.black.opacity(0.65)
                                        : event.category.badgeTextColor(isDark: isDark)
                                )
                        }
                    } else {
                        Circle().fill(Color.clear)
                    }
                }
                .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        isSelected ? accent :
                        isToday ? accent.opacity(0.14) : Color.clear
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isToday && !isSelected ? accent.opacity(0.6) : .clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Calendar Helpers

    private func monthStartDate(forOffset offset: Int) -> Date? {
        let cal = activeCalendar
        let anchor = (calendarSystem == .hijri)
            ? prayerManager.hijriAdjustedDate(for: prayerManager.selectedDate)
            : prayerManager.selectedDate
        let comps = cal.dateComponents([.year, .month], from: anchor)
        guard let startOfCurrentMonth = cal.date(from: comps) else { return nil }
        return cal.date(byAdding: .month, value: offset, to: startOfCurrentMonth)
    }

    private func leadingWeekdayOffset(for monthStart: Date) -> Int {
        let realFirstDay: Date = {
            if calendarSystem == .hijri && prayerManager.hijriDayOffset != 0 {
                return prayerManager.gregorianCalendar.date(
                    byAdding: .day,
                    value: -prayerManager.hijriDayOffset,
                    to: monthStart
                ) ?? monthStart
            }
            return monthStart
        }()
        let weekday = prayerManager.gregorianCalendar.component(.weekday, from: realFirstDay)
        return (weekday + 5) % 7
    }

    private func generateDaysInMonth(for monthStart: Date) -> [Date] {
        let cal = activeCalendar
        guard let range = cal.range(of: .day, in: .month, for: monthStart) else { return [] }
        return range.compactMap { day -> Date? in
            cal.date(byAdding: .day, value: day - 1, to: monthStart)
        }
    }

    private static let westernMonthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        formatter.calendar = cal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    private static let hijriMonthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.firstWeekday = 2
        formatter.calendar = cal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM yyyy 'AH'"
        return formatter
    }()

    private func calendarLegendDot(color: Color, label: String, textColor: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
        }
    }

    private func primaryMonthTitle(for monthStart: Date) -> String {
        let formatter = (calendarSystem == .western) ? Self.westernMonthFormatter : Self.hijriMonthFormatter
        return formatter.string(from: monthStart)
    }

    private func secondaryMonthSubtitle(for monthStart: Date) -> String {
        let days = generateDaysInMonth(for: monthStart)
        let lastDay = days.last ?? monthStart

        if calendarSystem == .western {
            let startHijri = prayerManager.hijriAdjustedDate(for: monthStart)
            let endHijri = prayerManager.hijriAdjustedDate(for: lastDay)
            let startComps = prayerManager.hijriCalendar.dateComponents([.year, .month], from: startHijri)
            let endComps = prayerManager.hijriCalendar.dateComponents([.year, .month], from: endHijri)

            if startComps.year == endComps.year && startComps.month == endComps.month {
                return Self.hijriMonthFormatter.string(from: startHijri)
            } else if startComps.year == endComps.year {
                let startMonthName = Self.hijriMonthNameOnlyFormatter.string(from: startHijri)
                let endFull = Self.hijriMonthFormatter.string(from: endHijri)
                return "\(startMonthName) – \(endFull)"
            } else {
                return "\(Self.hijriMonthFormatter.string(from: startHijri)) – \(Self.hijriMonthFormatter.string(from: endHijri))"
            }
        } else {
            let realStart = prayerManager.gregorianCalendar.date(
                byAdding: .day,
                value: -prayerManager.hijriDayOffset,
                to: monthStart
            ) ?? monthStart
            let realEnd = prayerManager.gregorianCalendar.date(
                byAdding: .day,
                value: -prayerManager.hijriDayOffset,
                to: lastDay
            ) ?? lastDay
            let startComps = prayerManager.gregorianCalendar.dateComponents([.year, .month], from: realStart)
            let endComps = prayerManager.gregorianCalendar.dateComponents([.year, .month], from: realEnd)

            if startComps.year == endComps.year && startComps.month == endComps.month {
                return Self.westernMonthFormatter.string(from: realStart)
            } else if startComps.year == endComps.year {
                let startMonthName = Self.westernMonthNameOnlyFormatter.string(from: realStart)
                let endFull = Self.westernMonthFormatter.string(from: realEnd)
                return "\(startMonthName) – \(endFull)"
            } else {
                return "\(Self.westernMonthFormatter.string(from: realStart)) – \(Self.westernMonthFormatter.string(from: realEnd))"
            }
        }
    }

    private static let hijriMonthNameOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.firstWeekday = 2
        formatter.calendar = cal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM"
        return formatter
    }()

    private static let westernMonthNameOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        formatter.calendar = cal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM"
        return formatter
    }()
}

#if DEBUG
#Preview {
    CalendarPickerView()
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
        .environmentObject(RamadanFastStore())
}
#endif
