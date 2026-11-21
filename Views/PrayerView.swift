import SwiftUI

struct PrayerView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    @State private var dragOffset: CGFloat = 0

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
                VStack(spacing: 18) {
                    headerBar(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                    heroCard(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                    dateScrollerBar(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                    scheduleListCard(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                    calculationFooter(secondaryText: secondaryText)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
        }
    }

    // MARK: - Top Header Bar (Clean Location + Active Method Badge)

    private func headerBar(card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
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

            Text("v\(ThemeManager.appVersion)")
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(secondaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(card, in: Capsule())
                .overlay(Capsule().stroke(border, lineWidth: 1))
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

            // Progress bar across active prayer window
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

    // MARK: - Date Scroller Bar (Left/Right chevrons + Clickable Today Reset Pill)

    private func dateScrollerBar(card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy(duration: 0.22)) {
                    prayerManager.stepDate(byDays: -1)
                }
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
                    Text(prayerManager.formattedGregorianDate)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(primaryText)

                    if !prayerManager.isViewingToday {
                        Button {
                            withAnimation(.snappy(duration: 0.25)) {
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

                Text(prayerManager.formattedHijriDate)
                    .font(.caption)
                    .foregroundStyle(secondaryText)
            }
            .offset(x: dragOffset * 0.2)

            Spacer()

            Button {
                withAnimation(.snappy(duration: 0.22)) {
                    prayerManager.stepDate(byDays: 1)
                }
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

    // MARK: - Prayer Schedule List (Swipe Left or Right Directly on Prayers to Change Date)

    private func scheduleListCard(card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
        VStack(spacing: 6) {
            ForEach(prayerManager.dailySchedule) { item in
                prayerRow(for: item, primaryText: primaryText, secondaryText: secondaryText, accent: accent)
            }
        }
        .padding(10)
        .offset(x: dragOffset)
        .background(card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .gesture(horizontalDateSwipeGesture)
        .sensoryFeedback(.selection, trigger: prayerManager.selectedDate)
    }

    private var horizontalDateSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                // Smooth horizontal resistance while swiping across the prayer list
                if abs(value.translation.width) > abs(value.translation.height) {
                    dragOffset = value.translation.width * 0.45
                }
            }
            .onEnded { value in
                withAnimation(.snappy(duration: 0.24)) {
                    if value.translation.width < -45 {
                        prayerManager.stepDate(byDays: 1)
                    } else if value.translation.width > 45 {
                        prayerManager.stepDate(byDays: -1)
                    }
                    dragOffset = 0
                }
            }
    }

    private func prayerRow(for item: ScheduledPrayerItem, primaryText: Color, secondaryText: Color, accent: Color) -> some View {
        let isHighlighted = item.isCurrent || item.isNext

        return HStack(spacing: 14) {
            Image(systemName: item.slot.systemIcon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(
                    item.isCurrent ? accent :
                    item.isNext ? primaryText : secondaryText
                )
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(item.slot.rawValue)
                        .font(.body.weight(isHighlighted ? .semibold : .regular))
                        .foregroundStyle(isHighlighted ? primaryText : primaryText.opacity(0.8))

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
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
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

    // MARK: - Calculation Footer

    private func calculationFooter(secondaryText: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.draw.fill")
                .font(.caption2)
            Text("Swipe left or right on the prayers to change date • \(prayerManager.authority.shortLabel)")
                .font(.caption2)
        }
        .foregroundStyle(secondaryText.opacity(0.75))
        .padding(.top, 2)
    }
}

#Preview {
    PrayerView()
        .environmentObject(LocationManager())
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
}
