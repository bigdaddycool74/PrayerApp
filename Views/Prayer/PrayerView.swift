import SwiftUI

struct PrayerView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var notificationManager: NotificationManager
    @EnvironmentObject private var quranManager: QuranManager
    @EnvironmentObject private var ramadanFastStore: RamadanFastStore
    @Environment(\.colorScheme) private var systemScheme

    private let warmGold = Color(red: 0.831, green: 0.686, blue: 0.216) // #D4AF37
    @Environment(\.scenePhase) private var scenePhase

    @Binding var selectedTab: AppTab

    @State private var dragOffset: CGFloat = 0
    @State private var swipeTransitionDirection: Int = 1
    @State private var isShowingCalendarPicker: Bool = false
    @State private var isShowingRamadanFastSheet: Bool = false

    /// Active prayer slot whose notification mode sheet is open.
    @State private var activeNotificationSheetSlot: PrayerSlot?
    /// Alert shown when tapping any prayer bell icon while master notifications are off.
    @State private var isShowingDisabledNotificationsAlert: Bool = false

    init(selectedTab: Binding<AppTab> = .constant(.prayer)) {
        self._selectedTab = selectedTab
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

            VStack(spacing: 10) {
                heroCard(accent: accent)
                dateScrollerBar(isDark: isDark, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                scheduleListCard(
                    isDark: isDark,
                    card: card,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    border: border,
                    accent: accent
                )
                weeklyCompletionTrackerCard(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 6)
        }
        .sheet(isPresented: $isShowingCalendarPicker) {
            CalendarPickerView()
                .environmentObject(prayerManager)
                .environmentObject(themeManager)
                .environmentObject(ramadanFastStore)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingRamadanFastSheet) {
            let info = RamadanFastStore.ramadanInfo(
                for: prayerManager.selectedDate,
                hijriDayOffset: prayerManager.hijriDayOffset
            )
            RamadanFastSheet(
                initialHijriYear: info?.hijriYear,
                initialDay: info?.day
            )
            .environmentObject(prayerManager)
            .environmentObject(ramadanFastStore)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $activeNotificationSheetSlot) { slot in
            notificationModePickerSheet(
                for: slot,
                isDark: isDark,
                bg: bg,
                card: card,
                primaryText: primaryText,
                secondaryText: secondaryText,
                border: border
            )
            .presentationDetents([.height(310)])
            .presentationDragIndicator(.visible)
        }
        .alert("Notifications Disabled", isPresented: $isShowingDisabledNotificationsAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Turn On & Fix") {
                notificationManager.shouldHighlightMasterToggle = true
                withAnimation(.snappy(duration: 0.25)) {
                    selectedTab = .settings
                }
            }
        } message: {
            Text("Prayer Times notifications are turned off in Settings.")
        }
        .onAppear {
            prayerManager.reloadCompletionLogFromSharedStore()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                prayerManager.reloadCompletionLogFromSharedStore()
            }
        }
    }

    // MARK: - Compact Top Hero Card (Current Prayer on Left + Location Pill on Right)

    private func heroCard(accent: Color) -> some View {
        // The hero card sits on an always-dark sky gradient, so it uses fixed light text.
        let phase = SkyPhase(slot: prayerManager.currentActivePrayer)
        let primaryText = Color.white
        let secondaryText = Color.white.opacity(0.62)
        let border = Color.white.opacity(0.10)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text(prayerManager.displayName(for: prayerManager.currentActivePrayer, on: Date()))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(primaryText)

                Spacer()

                HStack(spacing: 5) {
                    Image(systemName: locationManager.isUsingFallback ? "location.slash.fill" : "location.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)

                    Text(locationManager.cityName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(primaryText.opacity(0.9))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(primaryText.opacity(0.06), in: Capsule())
                .overlay(Capsule().stroke(border, lineWidth: 1))
            }

            // Compact 38pt horizon curve replaces the old 5pt bar; the negative top padding
            // tucks its low edges under the title row so total hero height stays ~unchanged.
            SolarHorizonArcView(
                phase: phase,
                windowProgress: prayerManager.activeWindowProgress,
                accent: accent
            )
            .padding(.top, -6)
            .padding(.bottom, 2)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let now = context.date
                let nextTimestamp = prayerManager.normalizedToMinute(prayerManager.nextPrayerTimestamp)
                let maghribTimestamp = prayerManager.normalizedToMinute(prayerManager.todayMaghribTimestamp)
                let isSuhoorMode = prayerManager.isFastingDay(nextTimestamp)
                    && prayerManager.nextUpcomingPrayer == .fajr
                let isIftarMode = prayerManager.isFastingDay(now)
                    && now < maghribTimestamp
                    && [.fajr, .sunrise, .dhuhr, .asr].contains(prayerManager.currentActivePrayer)

                let resolvedSuhoorTimestamp: Date = {
                    if prayerManager.gregorianCalendar.isDate(nextTimestamp, inSameDayAs: prayerManager.selectedDate),
                       let fajrRowTime = prayerManager.dailySchedule.first(where: { $0.slot == .fajr })?.time {
                        return fajrRowTime
                    }
                    return prayerManager.scheduleItems(for: nextTimestamp)
                        .first(where: { $0.slot == .fajr })?.time ?? nextTimestamp
                }()

                let targetTimestamp: Date = isIftarMode
                    ? maghribTimestamp
                    : (isSuhoorMode ? resolvedSuhoorTimestamp : nextTimestamp)
                let countdown = formattedCountdown(until: targetTimestamp, now: now)
                let highlightColor = (isSuhoorMode || isIftarMode) ? warmGold : accent

                HStack {
                    Label {
                        if isSuhoorMode {
                            Text("Suhoor Ends (Fajr) ")
                                .foregroundStyle(warmGold)
                                .fontWeight(.semibold) +
                            Text("in ")
                                .foregroundStyle(secondaryText) +
                            Text(countdown)
                                .foregroundStyle(warmGold)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        } else if isIftarMode {
                            Text("Iftar (Maghrib) ")
                                .foregroundStyle(warmGold)
                                .fontWeight(.semibold) +
                            Text("in ")
                                .foregroundStyle(secondaryText) +
                            Text(countdown)
                                .foregroundStyle(warmGold)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        } else {
                            Text("Next: ")
                                .foregroundStyle(secondaryText) +
                            Text(prayerManager.displayName(for: prayerManager.nextUpcomingPrayer, on: targetTimestamp))
                                .foregroundStyle(primaryText)
                                .fontWeight(.semibold) +
                            Text(" in ")
                                .foregroundStyle(secondaryText) +
                            Text(countdown)
                                .foregroundStyle(accent)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                    } icon: {
                        Image(systemName: (isSuhoorMode || isIftarMode) ? "moon.stars.fill" : "clock.fill")
                            .font(.caption)
                            .foregroundStyle(highlightColor)
                    }
                    .font(.subheadline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: countdown)

                    Spacer()

                    Text(prayerManager.formattedTime(targetTimestamp))
                        .font(.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle((isSuhoorMode || isIftarMode) ? warmGold.opacity(0.90) : secondaryText)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: targetTimestamp)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(
            ZStack {
                phase.gradient
                RadialGradient(
                    colors: [phase.orbColor.opacity(0.10), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 240
                )
            }
            .animation(.easeInOut(duration: 0.8), value: phase)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }

    private func formattedCountdown(until target: Date, now: Date) -> String {
        let remaining = max(0, Int(target.timeIntervalSince(now)))
        let hours = remaining / 3600
        let minutes = (remaining % 3600) / 60
        let seconds = remaining % 60

        if hours >= 1 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m \(String(format: "%02d", seconds))s"
        }
    }

    // MARK: - Date Scroller Bar

    private func dateScrollerBar(
        isDark: Bool,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let activeEvent = prayerManager.hijriEvent(for: prayerManager.selectedDate)

        return HStack(spacing: 8) {
            Button {
                stepDateWithSlideEffect(byDays: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(primaryText.opacity(0.85))
                    .frame(width: 34, height: 34)
                    .background(primaryText.opacity(0.06), in: Circle())
            }
            .accessibilityLabel("Previous Day")

            Spacer(minLength: 4)

            VStack(spacing: 4) {
                Button {
                    isShowingCalendarPicker = true
                } label: {
                    HStack(spacing: 5) {
                        Text(prayerManager.formattedGregorianDate)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)

                        Image(systemName: "calendar")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(accent)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    isShowingCalendarPicker = true
                } label: {
                    Text(prayerManager.formattedHijriDate)
                        .font(.caption)
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .buttonStyle(.plain)

                // Always preserve Today / Back to Today indicator right below the Hijri date
                ZStack {
                    if prayerManager.isViewingToday {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(accent)
                                .frame(width: 5, height: 5)
                            Text("Today")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(secondaryText)
                        }
                        .transition(.opacity)
                    } else {
                        Button {
                            swipeTransitionDirection = prayerManager.selectedDate > Date() ? -1 : 1
                            withAnimation(.snappy(duration: 0.28)) {
                                prayerManager.resetToToday()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 9, weight: .bold))
                                Text("Back to Today")
                                    .font(.caption2.weight(.bold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 2.5)
                            .background(accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(height: 18)

                let ramadanInfo = RamadanFastStore.ramadanInfo(
                    for: prayerManager.selectedDate,
                    hijriDayOffset: prayerManager.hijriDayOffset
                )
                let showFridayKahf = prayerManager.isFriday(prayerManager.selectedDate) && prayerManager.showAlKahfFridayShortcut
                if let ramadanInfo {
                    ramadanDateCardPill(info: ramadanInfo, isDark: isDark)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else if showFridayKahf {
                    Button {
                        quranManager.pendingSurahToOpen = 18
                        withAnimation(.snappy(duration: 0.25)) {
                            selectedTab = .quran
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(warmGold)
                            Text("Jumu'ah • Read Surah Al-Kahf →")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(isDark ? Color(red: 0.94, green: 0.80, blue: 0.36) : Color(red: 0.62, green: 0.48, blue: 0.08))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 20)
                        .background(Capsule().fill(warmGold.opacity(isDark ? 0.16 : 0.13)))
                        .overlay(Capsule().stroke(warmGold.opacity(0.45), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else if let event = activeEvent {
                    hijriEventPill(event: event, isDark: isDark)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .offset(x: dragOffset * 0.25)

            Spacer(minLength: 4)

            Button {
                stepDateWithSlideEffect(byDays: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(primaryText.opacity(0.85))
                    .frame(width: 34, height: 34)
                    .background(primaryText.opacity(0.06), in: Circle())
            }
            .accessibilityLabel("Next Day")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
        .gesture(horizontalDateSwipeGesture)
    }

    private func ramadanDateCardPill(info: RamadanDateInfo, isDark: Bool) -> some View {
        let fasted = ramadanFastStore.fastedCount(for: info.hijriYear)
        let qada = ramadanFastStore.qadaRemainingCount
        let isFuture = RamadanFastStore.isFutureRamadanDay(
            hijriYear: info.hijriYear,
            day: info.day,
            hijriDayOffset: prayerManager.hijriDayOffset
        )
        let summaryText = qada > 0
            ? "\(fasted)/30 Fasted • \(qada) Qada"
            : "\(fasted)/30 Fasted • Day \(info.day)"

        return Button {
            isShowingRamadanFastSheet = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(warmGold)

                Text(summaryText)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(isDark ? Color(red: 0.94, green: 0.80, blue: 0.36) : Color(red: 0.62, green: 0.48, blue: 0.08))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(isFuture ? "Upcoming" : "Log Day")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(isFuture ? (isDark ? Color.white.opacity(0.65) : Color.black.opacity(0.55)) : .black)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule().fill(isFuture ? Color.white.opacity(isDark ? 0.12 : 0.10) : warmGold)
                    )
                    .fixedSize()
            }
            .padding(.leading, 8)
            .padding(.trailing, 4)
            .frame(height: 20)
            .background(Capsule().fill(warmGold.opacity(isDark ? 0.16 : 0.13)))
            .overlay(Capsule().stroke(warmGold.opacity(0.45), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ramadan Fasting Tracker: \(summaryText)")
    }

    private func hijriEventPill(event: HijriEventBadge, isDark: Bool) -> some View {
        let fg = event.category.badgeTextColor(isDark: isDark)
        let isEid = event.category == .eid
        let primary = event.category.primaryColor
        let secondary = event.category.secondaryColor

        return HStack(spacing: 4) {
            Image(systemName: event.icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(isEid ? secondary : fg)

            Text(event.title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(fg)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 9)
        .frame(height: 20)
        .background(
            Capsule().fill(
                isEid
                    ? AnyShapeStyle(
                        LinearGradient(
                            colors: [primary.opacity(isDark ? 0.20 : 0.14), secondary.opacity(isDark ? 0.18 : 0.12)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    : AnyShapeStyle(primary.opacity(isDark ? 0.14 : 0.12))
            )
        )
        .overlay(
            Capsule().stroke(
                isEid
                    ? AnyShapeStyle(
                        LinearGradient(
                            colors: [primary.opacity(0.55), secondary.opacity(0.55)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    : AnyShapeStyle(primary.opacity(isDark ? 0.35 : 0.30)),
                lineWidth: 0.8
            )
        )
    }

    // MARK: - Prayer Schedule List (With Checkmark Circles + Monochrome Grey Notification Icons)

    private func scheduleListCard(
        isDark: Bool,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        VStack(spacing: 4) {
            ForEach(prayerManager.dailySchedule) { item in
                prayerRow(
                    for: item,
                    isDark: isDark,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    accent: accent
                )
            }
        }
        .padding(8)
        .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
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

    private func prayerRow(
        for item: ScheduledPrayerItem,
        isDark: Bool,
        primaryText: Color,
        secondaryText: Color,
        accent: Color
    ) -> some View {
        let isActiveWindow = item.isCurrent && item.slot.isObligatoryPrayer
        let isHighlighted = isActiveWindow || item.isNext
        let canTrack = prayerManager.canTrackPrayer(item)
        let isCompleted = canTrack && prayerManager.isPrayerCompleted(item.slot)
        let notifMode = notificationManager.mode(for: item.slot)
        let masterEnabled = notificationManager.isPrayerNotificationsEnabled

        return HStack(spacing: 12) {
            if item.slot.isObligatoryPrayer {
                Button {
                    guard prayerManager.canTrackPrayer(item) else { return }
                    withAnimation(.snappy(duration: 0.2)) {
                        prayerManager.togglePrayerCompletion(item.slot)
                    }
                } label: {
                    ZStack {
                        Circle()
                            .stroke(
                                isCompleted ? accent : secondaryText.opacity(canTrack ? 0.45 : 0.16),
                                lineWidth: 1.8
                            )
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
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canTrack)
                .sensoryFeedback(.impact(weight: .light), trigger: isCompleted)
            } else {
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(secondaryText.opacity(0.5))
                    .frame(width: 26, height: 26)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(prayerManager.displayName(for: item.slot, on: prayerManager.selectedDate))
                        .font(.body.weight(isHighlighted ? .semibold : .regular))
                        .foregroundStyle(isHighlighted ? primaryText : primaryText.opacity(0.82))

                    if isActiveWindow {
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
                    isActiveWindow ? accent :
                    item.isNext ? primaryText : secondaryText
                )

            Button {
                if masterEnabled {
                    activeNotificationSheetSlot = item.slot
                } else {
                    isShowingDisabledNotificationsAlert = true
                }
            } label: {
                Group {
                    if masterEnabled {
                        Image(systemName: notifMode.systemIcon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(notifMode.monochromeColor(isDark: isDark))
                    } else {
                        Image(systemName: "bell.slash.badge.exclamationmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(PrayerNotificationMode.disabledMonochromeColor(isDark: isDark))
                    }
                }
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.slot.rawValue) notification: \(masterEnabled ? notifMode.label : "Disabled")")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(
                    isActiveWindow ? accent.opacity(0.14) :
                    item.isNext ? primaryText.opacity(0.05) : .clear
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(
                    isActiveWindow ? accent.opacity(0.45) :
                    item.isNext ? primaryText.opacity(0.10) : .clear,
                    lineWidth: 1
                )
        )
    }

    // MARK: - Monochrome Notification Mode Bottom Sheet

    private func notificationModePickerSheet(
        for slot: PrayerSlot,
        isDark: Bool,
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color
    ) -> some View {
        let currentMode = notificationManager.mode(for: slot)

        return ZStack {
            bg.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(slot.rawValue) Alert")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(primaryText)
                        Text("Select notification behavior for \(slot.rawValue)")
                            .font(.caption)
                            .foregroundStyle(secondaryText)
                    }
                    Spacer()
                    Button {
                        activeNotificationSheetSlot = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(secondaryText)
                            .frame(width: 30, height: 30)
                            .background(card, in: Circle())
                    }
                }

                VStack(spacing: 8) {
                    ForEach(PrayerNotificationMode.allCases) { option in
                        let isSelected = (currentMode == option)
                        Button {
                            notificationManager.setMode(option, for: slot)
                            activeNotificationSheetSlot = nil
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: option.systemIcon)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(option.monochromeColor(isDark: isDark))
                                    .frame(width: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option == .athan ? "Athan — \(notificationManager.selectedReciter.displayName)" : option.label)
                                        .font(.subheadline.weight(isSelected ? .bold : .medium))
                                        .foregroundStyle(primaryText)
                                    Text(option.subtitle(reciterName: notificationManager.selectedReciter.displayName))
                                        .font(.caption2)
                                        .foregroundStyle(secondaryText)
                                }

                                Spacer()

                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(PrayerNotificationMode.athan.monochromeColor(isDark: isDark))
                                } else {
                                    Image(systemName: "circle")
                                        .font(.body)
                                        .foregroundStyle(secondaryText.opacity(0.35))
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(
                                isSelected ? primaryText.opacity(0.08) : card,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(isSelected ? primaryText.opacity(0.28) : border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(20)
        }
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

        return HStack(spacing: 0) {
            ForEach(weekItems) { dayItem in
                Button {
                    let delta = prayerManager.gregorianCalendar.dateComponents([.day], from: prayerManager.selectedDate, to: dayItem.date).day ?? 0
                    if delta != 0 {
                        stepDateWithSlideEffect(byDays: delta)
                    }
                } label: {
                    ZStack {
                        Circle()
                            .stroke(
                                dayItem.completedCount == 0
                                    ? primaryText.opacity(0.14)
                                    : primaryText.opacity(0.10),
                                lineWidth: 3.5
                            )
                            .frame(width: 34, height: 34)

                        if dayItem.completedCount > 0 && dayItem.progressFraction > 0 {
                            Circle()
                                .trim(from: 0, to: dayItem.progressFraction)
                                .stroke(
                                    accent,
                                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                                )
                                .frame(width: 34, height: 34)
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
                    .padding(.vertical, 1)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }
}

#if DEBUG
#Preview {
    PrayerView()
        .environmentObject(LocationManager())
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
        .environmentObject(NotificationManager())
        .environmentObject(QuranManager())
        .environmentObject(RamadanFastStore())
}
#endif
