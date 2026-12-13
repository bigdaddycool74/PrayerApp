import SwiftUI

struct RamadanFastSheet: View {
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var ramadanFastStore: RamadanFastStore
    @Environment(\.dismiss) private var dismiss

    let initialHijriYear: Int?
    let initialDay: Int?

    @State private var selectedHijriYear: Int = 1448
    @State private var selectedDay: Int = 1
    @State private var didInitializeSelection: Bool = false
    @State private var hapticTrigger: Int = 0

    // Dark-OLED Palette
    private let oledBg = Color(red: 0.043, green: 0.047, blue: 0.055)       // #0B0C0E
    private let oledCard = Color(red: 0.078, green: 0.086, blue: 0.102)     // #14161A
    private let warmGold = Color(red: 0.831, green: 0.686, blue: 0.216)     // #D4AF37
    private let emerald = Color(red: 0.063, green: 0.725, blue: 0.506)      // #10B981
    private let amber = Color(red: 0.961, green: 0.620, blue: 0.043)        // #F59E0B
    private let cardBorder = Color.white.opacity(0.09)
    private let secondaryText = Color.white.opacity(0.62)

    init(initialHijriYear: Int? = nil, initialDay: Int? = nil) {
        self.initialHijriYear = initialHijriYear
        self.initialDay = initialDay
    }

    private var currentHijriYear: Int {
        RamadanFastStore.currentHijriComponents(
            now: Date(),
            hijriDayOffset: prayerManager.hijriDayOffset
        ).year
    }

    private var isSelectedDayFuture: Bool {
        RamadanFastStore.isFutureRamadanDay(
            hijriYear: selectedHijriYear,
            day: selectedDay,
            now: Date(),
            hijriDayOffset: prayerManager.hijriDayOffset
        )
    }

    private var selectedDayStatus: RamadanDayStatus {
        ramadanFastStore.status(hijriYear: selectedHijriYear, day: selectedDay)
    }

    var body: some View {
        ZStack {
            oledBg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    headerBar
                    summaryStatsRow
                    thirtyDayGridCard
                    selectedDayActionCard
                    qadaTrackerCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.impact(weight: .light), trigger: hapticTrigger)
        .onAppear {
            guard !didInitializeSelection else { return }
            didInitializeSelection = true

            let resolvedYear = initialHijriYear ?? ramadanFastStore.defaultDisplayHijriYear(
                referenceDate: prayerManager.selectedDate,
                hijriDayOffset: prayerManager.hijriDayOffset
            )
            selectedHijriYear = resolvedYear

            if let initialDay, (1...30).contains(initialDay) {
                selectedDay = initialDay
            } else if let todayRamadan = RamadanFastStore.ramadanInfo(
                for: Date(),
                hijriDayOffset: prayerManager.hijriDayOffset
            ), todayRamadan.hijriYear == resolvedYear {
                selectedDay = todayRamadan.day
            } else {
                selectedDay = 1
            }
        }
    }

    // MARK: - Header & Hijri Year Selector

    private var headerBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(warmGold.opacity(0.16))
                        .frame(width: 38, height: 38)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(warmGold.opacity(0.35), lineWidth: 1)
                        )
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(warmGold)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Ramadan & Qada")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Fasting log & make-up tracker")
                        .font(.caption2)
                        .foregroundStyle(secondaryText)
                }
            }

            Spacer(minLength: 6)

            // Hijri Year Switcher
            HStack(spacing: 4) {
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        selectedHijriYear = max(1400, selectedHijriYear - 1)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous Hijri Year")

                Text("\(selectedHijriYear) AH")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(warmGold)
                    .padding(.horizontal, 4)

                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        selectedHijriYear = min(currentHijriYear + 1, selectedHijriYear + 1)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(selectedHijriYear >= currentHijriYear + 1 ? secondaryText.opacity(0.35) : .white.opacity(0.85))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(selectedHijriYear >= currentHijriYear + 1)
                .accessibilityLabel("Next Hijri Year")
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(oledCard, in: Capsule())
            .overlay(Capsule().stroke(cardBorder, lineWidth: 1))

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(secondaryText)
                    .frame(width: 32, height: 32)
                    .background(oledCard, in: Circle())
                    .overlay(Circle().stroke(cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }

    // MARK: - Summary Stats Row

    private var summaryStatsRow: some View {
        let fasted = ramadanFastStore.fastedCount(for: selectedHijriYear)
        let excused = ramadanFastStore.excusedQadaCount(for: selectedHijriYear)
        let remaining = ramadanFastStore.daysRemainingCount(for: selectedHijriYear)

        return HStack(spacing: 10) {
            statTile(title: "Fasted", value: "\(fasted)", accent: emerald)
            statTile(title: "Missed (Qada)", value: "\(excused)", accent: amber)
            statTile(title: "Days Remaining", value: "\(remaining)", accent: warmGold)
        }
    }

    private func statTile(title: String, value: String, accent: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(accent)
                .contentTransition(.numericText())

            Text(title)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(oledCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(accent.opacity(0.28), lineWidth: 1)
        )
    }

    // MARK: - 30-Day Interactive Grid

    private var thirtyDayGridCard: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)
        let now = Date()

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Ramadan \(selectedHijriYear) AH")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)

                Spacer()

                HStack(spacing: 10) {
                    legendDot(color: emerald, label: "Fasted")
                    legendDot(color: amber, label: "Qada")
                }
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(1...30, id: \.self) { day in
                    let isFuture = RamadanFastStore.isFutureRamadanDay(
                        hijriYear: selectedHijriYear,
                        day: day,
                        now: now,
                        hijriDayOffset: prayerManager.hijriDayOffset
                    )
                    let status = ramadanFastStore.status(hijriYear: selectedHijriYear, day: day)
                    let isSelected = (selectedDay == day)

                    Button {
                        withAnimation(.snappy(duration: 0.18)) {
                            selectedDay = day
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Text("\(day)")
                                .font(.system(size: 13.5, weight: isSelected ? .heavy : .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(dayTextColor(status: status, isFuture: isFuture))

                            Image(systemName: dayBadgeIcon(status: status, isFuture: isFuture))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(dayBadgeColor(status: status, isFuture: isFuture))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(dayFillColor(status: status, isSelected: isSelected))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(
                                    isSelected ? warmGold : dayBorderColor(status: status),
                                    lineWidth: isSelected ? 1.8 : 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isFuture)
                    .opacity(isFuture ? 0.32 : 1.0)
                    .accessibilityLabel("Ramadan Day \(day), \(isFuture ? "Upcoming" : status.label)")
                }
            }
        }
        .padding(14)
        .background(oledCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(cardBorder, lineWidth: 1)
        )
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(secondaryText)
        }
    }

    private func dayTextColor(status: RamadanDayStatus, isFuture: Bool) -> Color {
        if isFuture { return secondaryText }
        switch status {
        case .fasted: return emerald
        case .excusedQada: return amber
        case .unlogged: return .white.opacity(0.9)
        }
    }

    private func dayBadgeIcon(status: RamadanDayStatus, isFuture: Bool) -> String {
        if isFuture { return "lock.fill" }
        switch status {
        case .fasted: return "checkmark"
        case .excusedQada: return "exclamationmark"
        case .unlogged: return "circle"
        }
    }

    private func dayBadgeColor(status: RamadanDayStatus, isFuture: Bool) -> Color {
        if isFuture { return secondaryText.opacity(0.6) }
        switch status {
        case .fasted: return emerald
        case .excusedQada: return amber
        case .unlogged: return Color.white.opacity(0.24)
        }
    }

    private func dayFillColor(status: RamadanDayStatus, isSelected: Bool) -> Color {
        switch status {
        case .fasted: return emerald.opacity(isSelected ? 0.24 : 0.14)
        case .excusedQada: return amber.opacity(isSelected ? 0.24 : 0.14)
        case .unlogged: return Color.white.opacity(isSelected ? 0.08 : 0.03)
        }
    }

    private func dayBorderColor(status: RamadanDayStatus) -> Color {
        switch status {
        case .fasted: return emerald.opacity(0.45)
        case .excusedQada: return amber.opacity(0.45)
        case .unlogged: return Color.white.opacity(0.08)
        }
    }

    // MARK: - Selected Day Status Selector

    private var selectedDayActionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ramadan Day \(selectedDay) • \(selectedHijriYear) AH")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(isSelectedDayFuture ? "This day has not arrived yet." : "Tap to update status for this day")
                        .font(.caption2)
                        .foregroundStyle(secondaryText)
                }

                Spacer()

                if !isSelectedDayFuture {
                    Text(selectedDayStatus.shortLabel)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(
                            selectedDayStatus == .fasted ? emerald :
                            selectedDayStatus == .excusedQada ? amber : secondaryText
                        )
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            (selectedDayStatus == .fasted ? emerald :
                             selectedDayStatus == .excusedQada ? amber : Color.white).opacity(0.14),
                            in: Capsule()
                        )
                }
            }

            HStack(spacing: 8) {
                statusActionButton(
                    status: .fasted,
                    title: "Fasted",
                    icon: "checkmark.circle.fill",
                    tint: emerald
                )

                statusActionButton(
                    status: .excusedQada,
                    title: "Missed (Qada)",
                    icon: "exclamationmark.circle.fill",
                    tint: amber
                )

                statusActionButton(
                    status: .unlogged,
                    title: "Unlogged",
                    icon: "circle",
                    tint: Color.white.opacity(0.75)
                )
            }
            .disabled(isSelectedDayFuture)
            .opacity(isSelectedDayFuture ? 0.45 : 1.0)
        }
        .padding(14)
        .background(oledCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(warmGold.opacity(0.25), lineWidth: 1)
        )
    }

    private func statusActionButton(
        status: RamadanDayStatus,
        title: String,
        icon: String,
        tint: Color
    ) -> some View {
        let isActive = (selectedDayStatus == status) && !isSelectedDayFuture

        return Button {
            withAnimation(.snappy(duration: 0.2)) {
                ramadanFastStore.setStatus(
                    status,
                    hijriYear: selectedHijriYear,
                    day: selectedDay,
                    hijriDayOffset: prayerManager.hijriDayOffset
                )
            }
            hapticTrigger += 1
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isActive ? .black : tint)

                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(isActive ? .black : .white.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(isActive ? tint : Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(isActive ? .clear : tint.opacity(0.32), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Qada (Make-Up Fasts) Section

    private var qadaTrackerCard: some View {
        let remaining = ramadanFastStore.qadaRemainingCount
        let totalExcused = ramadanFastStore.totalExcusedQadaDays
        let madeUp = ramadanFastStore.qadaMadeUpCount

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Qada (Make-Up Fasts)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text("\(totalExcused) missed logged • \(madeUp) made up")
                        .font(.caption2)
                        .foregroundStyle(secondaryText)
                }

                Spacer()

                // Manual - / + Qada adjustment stepper
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            ramadanFastStore.adjustQada(by: -1)
                        }
                        hapticTrigger += 1
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(remaining > 0 ? .white : secondaryText.opacity(0.35))
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.07), in: Circle())
                            .overlay(Circle().stroke(cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(remaining == 0)
                    .accessibilityLabel("Decrease Qada Remaining")

                    Text("\(remaining)")
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(remaining > 0 ? amber : emerald)
                        .frame(minWidth: 28)
                        .contentTransition(.numericText())

                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            ramadanFastStore.adjustQada(by: 1)
                        }
                        hapticTrigger += 1
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.07), in: Circle())
                            .overlay(Circle().stroke(cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Increase Qada Remaining")
                }
            }

            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    ramadanFastStore.logQadaMadeUp()
                }
                hapticTrigger += 1
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: remaining > 0 ? "checkmark.seal.fill" : "sparkles")
                        .font(.subheadline.weight(.bold))
                    Text(remaining > 0 ? "Log Qada Made Up" : "All Qada Fasts Completed")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(remaining > 0 ? .black : emerald)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(remaining > 0 ? emerald : emerald.opacity(0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(remaining > 0 ? .clear : emerald.opacity(0.35), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(remaining == 0)
        }
        .padding(14)
        .background(oledCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(remaining > 0 ? amber.opacity(0.35) : emerald.opacity(0.28), lineWidth: 1)
        )
    }
}

#if DEBUG
#Preview {
    RamadanFastSheet(initialHijriYear: 1448, initialDay: 11)
        .environmentObject(PrayerManager())
        .environmentObject(RamadanFastStore())
}
#endif
