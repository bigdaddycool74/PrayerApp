import SwiftUI

struct PrayerView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    @State private var dragOffset: CGFloat = 0
    @State private var swipeTransitionDirection: Int = 1 // 1 = forward (slide left), -1 = backward (slide right)
    @State private var isShowingCalendarPicker: Bool = false

    var body: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        ZStack {
            bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    headerBar(card: card, primaryText: primaryText, border: border, accent: accent)
                    heroCard(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                    dateScrollerBar(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                    scheduleListCard(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                    weeklyCompletionTrackerCard(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
        }
        .sheet(isPresented: $isShowingCalendarPicker) {
            CalendarPickerView()
                .environmentObject(prayerManager)
                .environmentObject(themeManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Top Header Bar (Location Pill Only — Version Number Moved exclusively to Settings)

    private func headerBar(card: Color, primaryText: Color, border: Color, accent: Color) -> some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: locationManager.isUsingFallback ? "location.slash.fill" : "location.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)

                Text(locationManager.cityName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(primaryText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(card, in: Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 1))

            Spacer()
        }
    }

    // MARK: - Top Hero Card

    private func heroCard(card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(accent)
                            .frame(width: 7, height: 7)

                        Text("NOW: \(prayerManager.currentActivePrayer.rawValue.uppercased())")
                            .font(.caption.weight(.bold))
                            .tracking(1.4)
                            .foregroundStyle(accent)
                    }

                    Text(prayerManager.currentActivePrayer.rawValue)
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                        .foregroundStyle(primaryText)
                }

                Spacer()

                Text(prayerManager.currentActivePrayer.arabicName)
                    .font(.system(size: 28, weight: .medium, design: .serif))
                    .foregroundStyle(primaryText.opacity(0.35))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(primaryText.opacity(0.08))
                        .frame(height: 5)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.7), accent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, geo.size.width * prayerManager.activeWindowProgress), height: 5)
                }
            }
            .frame(height: 5)

            HStack {
                Label {
                    Text("Next: ")
                        .foregroundStyle(secondaryText) +
                    Text(prayerManager.nextUpcomingPrayer.rawValue)
                        .foregroundStyle(primaryText)
                        .fontWeight(.semibold) +
                    Text(" in ")
                        .foregroundStyle(secondaryText) +
                    Text(prayerManager.countdownText)
                        .foregroundStyle(accent)
                        .fontWeight(.semibold)
                } icon: {
                    Image(systemName: "clock.fill")
                        .font(.caption)
                        .foregroundStyle(accent)
                }
                .font(.subheadline)

                Spacer()

                Text(prayerManager.formattedTime(prayerManager.nextPrayerTimestamp))
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(secondaryText)
            }
        }
        .padding(22)
        .background(
            ZStack {
                card
                RadialGradient(
                    colors: [accent.opacity(0.16), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 240
                )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }

    // MARK: - Date Scroller Bar (Click Date to Open Monthly Western/Hijri Calendar Picker)

    private func dateScrollerBar(card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
        HStack(spacing: 12) {
            Button {
                stepDateWithSlideEffect(byDays: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(primaryText.opacity(0.85))
                    .frame(width: 36, height: 36)
                    .background(primaryText.opacity(0.06), in: Circle())
            }
            .accessibilityLabel("Previous Day")

            Spacer()

            VStack(spacing: 3) {
                HStack(spacing: 8) {
                    Button {
                        isShowingCalendarPicker = true
                    } label: {
                        HStack(spacing: 5) {
                            Text(prayerManager.formattedGregorianDate)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(primaryText)

                            Image(systemName: "calendar")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                        }
                    }
                    .buttonStyle(.plain)

                    if !prayerManager.isViewingToday {
                        Button {
                            swipeTransitionDirection = prayerManager.selectedDate > Date() ? -1 : 1
                            withAnimation(.snappy(duration: 0.28)) {
                                prayerManager.resetToToday()
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 9, weight: .bold))
                                Text("Today")
                                    .font(.caption2.weight(.bold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(accent, in: Capsule())
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                }

                Button {
                    isShowingCalendarPicker = true
                } label: {
                    Text(prayerManager.formattedHijriDate)
                        .font(.caption)
                        .foregroundStyle(secondaryText)
                }
                .buttonStyle(.plain)
            }
            .offset(x: dragOffset * 0.25)

            Spacer()

            Button {
                stepDateWithSlideEffect(byDays: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(primaryText.opacity(0.85))
                    .frame(width: 36, height: 36)
                    .background(primaryText.opacity(0.06), in: Circle())
            }
            .accessibilityLabel("Next Day")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
        .gesture(horizontalDateSwipeGesture)
    }

    // MARK: - Prayer Schedule List (With Carousel Page-Slide Swipe Animation)

    private func scheduleListCard(card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
        VStack(spacing: 6) {
            ForEach(prayerManager.dailySchedule) { item in
                prayerRow(for: item, primaryText: primaryText, secondaryText: secondaryText, accent: accent)
            }
        }
        .padding(10)
        .background(card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
        .id(prayerManager.dateKey(for: prayerManager.selectedDate))
        .offset(x: dragOffset)
        .rotation3DEffect(
            .degrees(Double(dragOffset / 28)),
            axis: (x: 0, y: 1, z: 0)
        )
        .transition(
            .asymmetric(
                insertion: .move(edge: swipeTransitionDirection > 0 ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: swipeTransitionDirection > 0 ? .leading : .trailing).combined(with: .opacity)
            )
        )
        .contentShape(Rectangle())
        .gesture(horizontalDateSwipeGesture)
        .sensoryFeedback(.selection, trigger: prayerManager.selectedDate)
    }

    private func stepDateWithSlideEffect(byDays days: Int) {
        swipeTransitionDirection = days > 0 ? 1 : -1
        withAnimation(.snappy(duration: 0.28, extraBounce: 0.04)) {
            dragOffset = 0
            prayerManager.stepDate(byDays: days)
        }
    }

    private var horizontalDateSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                if abs(value.translation.width) > abs(value.translation.height) {
                    dragOffset = value.translation.width * 0.75
                }
            }
            .onEnded { value in
                if value.translation.width < -45 {
                    stepDateWithSlideEffect(byDays: 1)
                } else if value.translation.width > 45 {
                    stepDateWithSlideEffect(byDays: -1)
                } else {
                    withAnimation(.snappy(duration: 0.22)) {
                        dragOffset = 0
                    }
                }
            }
    }

    private func prayerRow(for item: ScheduledPrayerItem, primaryText: Color, secondaryText: Color, accent: Color) -> some View {
        let isHighlighted = item.isCurrent || item.isNext
        let isCompleted = prayerManager.isPrayerCompleted(item.slot)

        return HStack(spacing: 12) {
            if item.slot.isObligatoryPrayer {
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        prayerManager.togglePrayerCompletion(item.slot)
                    }
                } label: {
                    ZStack {
                        Circle()
                            .stroke(isCompleted ? accent : secondaryText.opacity(0.45), lineWidth: 1.8)
                            .frame(width: 22, height: 22)

                        if isCompleted {
                            Circle()
                                .fill(accent)
                                .frame(width: 22, height: 22)

                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .black))
                                .foregroundStyle(.black)
                        }
                    }
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .light), trigger: isCompleted)
            } else {
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(secondaryText.opacity(0.5))
                    .frame(width: 28, height: 28)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(item.slot.rawValue)
                        .font(.body.weight(isHighlighted ? .semibold : .regular))
                        .foregroundStyle(isHighlighted ? primaryText : primaryText.opacity(0.82))

                    if item.isCurrent {
                        Text("NOW")
                            .font(.system(size: 9, weight: .heavy))
                            .tracking(0.8)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent, in: Capsule())
                    } else if item.isNext {
                        Text("NEXT")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.16), in: Capsule())
                    }
                }
            }

            Spacer()

            Text(prayerManager.formattedTime(item.time))
                .font(.callout.monospacedDigit().weight(isHighlighted ? .semibold : .regular))
                .foregroundStyle(
                    item.isCurrent ? accent :
                    item.isNext ? primaryText : secondaryText
                )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    item.isCurrent ? accent.opacity(0.14) :
                    item.isNext ? primaryText.opacity(0.05) : .clear
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    item.isCurrent ? accent.opacity(0.45) :
                    item.isNext ? primaryText.opacity(0.10) : .clear,
                    lineWidth: 1
                )
        )
    }

    // MARK: - Bottom Weekly Prayer Completion Tracker (M T W T F S S Rings)

    private func weeklyCompletionTrackerCard(
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let weekItems = prayerManager.currentWeekTrackerItems

        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(weekItems) { dayItem in
                    Button {
                        let delta = prayerManager.gregorianCalendar.dateComponents([.day], from: prayerManager.selectedDate, to: dayItem.date).day ?? 0
                        if delta != 0 {
                            stepDateWithSlideEffect(byDays: delta)
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .stroke(primaryText.opacity(0.10), lineWidth: 3.5)
                                .frame(width: 36, height: 36)

                            if dayItem.completedCount > 0 {
                                Circle()
                                    .trim(from: 0, to: dayItem.progressFraction)
                                    .stroke(
                                        accent,
                                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                                    )
                                    .frame(width: 36, height: 36)
                                    .rotationEffect(.degrees(-90))
                            }

                            Text(dayItem.shortDaySymbol)
                                .font(.system(size: 12, weight: dayItem.isSelected || dayItem.isToday ? .heavy : .semibold, design: .rounded))
                                .foregroundStyle(
                                    dayItem.isSelected ? accent :
                                    dayItem.completedCount == 5 ? accent : primaryText.opacity(0.8)
                                )
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }
}

#Preview {
    PrayerView()
        .environmentObject(LocationManager())
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
}
