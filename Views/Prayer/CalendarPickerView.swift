import SwiftUI

enum CalendarDisplaySystem: String, CaseIterable, Identifiable {
    case western = "Western"
    case hijri = "Hijri"

    var id: String { rawValue }
}

struct CalendarPickerView: View {
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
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

                // Subtle hint for vertical month swiping
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.and.down")
                        .font(.caption2)
                    Text("Swipe up or down to browse months")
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

                // Up / Down Month Stepper Buttons
                HStack(spacing: 8) {
                    Button {
                        stepMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(primaryText)
                            .frame(width: 34, height: 34)
                            .background(primaryText.opacity(0.06), in: Circle())
                    }
                    .accessibilityLabel("Previous Month")

                    Button {
                        stepMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.down")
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
                        .frame(height: 46)
                }

                ForEach(days, id: \.self) { dayDate in
                    dayCell(
                        for: dayDate,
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
        for date: Date,
        primaryText: Color,
        secondaryText: Color,
        accent: Color
    ) -> some View {
        let isSelected = prayerManager.gregorianCalendar.isDate(date, inSameDayAs: prayerManager.selectedDate)
        let isToday = prayerManager.gregorianCalendar.isDateInToday(date)
        let primaryDayNum = activeCalendar.component(.day, from: date)
        let secondaryCalendar = (calendarSystem == .western) ? prayerManager.hijriCalendar : prayerManager.gregorianCalendar
        let secondaryDayNum = secondaryCalendar.component(.day, from: date)

        return Button {
            withAnimation(.snappy(duration: 0.22)) {
                prayerManager.selectedDate = date
            }
            dismiss()
        } label: {
            VStack(spacing: 2) {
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
            }
            .frame(maxWidth: .infinity)
            .frame(height: 46)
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
        let anchor = prayerManager.selectedDate
        let comps = cal.dateComponents([.year, .month], from: anchor)
        guard let startOfCurrentMonth = cal.date(from: comps) else { return nil }
        return cal.date(byAdding: .month, value: offset, to: startOfCurrentMonth)
    }

    private func leadingWeekdayOffset(for monthStart: Date) -> Int {
        let weekday = activeCalendar.component(.weekday, from: monthStart)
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

    private func primaryMonthTitle(for monthStart: Date) -> String {
        let formatter = (calendarSystem == .western) ? Self.westernMonthFormatter : Self.hijriMonthFormatter
        return formatter.string(from: monthStart)
    }

    private func secondaryMonthSubtitle(for monthStart: Date) -> String {
        let formatter = (calendarSystem == .western) ? Self.hijriMonthFormatter : Self.westernMonthFormatter
        return formatter.string(from: monthStart)
    }
}

#if DEBUG
#Preview {
    CalendarPickerView()
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
}
#endif
