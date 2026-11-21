import SwiftUI

enum SettingsSectionDestination: Hashable {
    case notifications
    case athanVoice
    case appearance
    case calculation
    case location
}

struct SettingsView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var notificationManager: NotificationManager
    @Environment(\.colorScheme) private var systemScheme

    @State private var navigationPath: [SettingsSectionDestination] = []

    var body: some View {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        NavigationStack(path: $navigationPath) {
            ZStack {
                bg.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 18) {
                    // Header
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Settings")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(primaryText)
                        Text("Tap a category to configure")
                            .font(.caption)
                            .foregroundStyle(secondaryText)
                    }
                    .padding(.top, 8)

                    // Clickable Category Rows (Fits on a single screen without scrolling)
                    VStack(spacing: 12) {
                        settingsCategoryRow(
                            destination: .notifications,
                            icon: "bell.badge.fill",
                            title: "Notifications & Athan",
                            subtitle: notificationManager.isPrayerNotificationsEnabled
                                ? "On • \(notificationManager.selectedReciter.displayName)"
                                : "Off",
                            card: card,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            border: border,
                            accent: accent
                        )

                        settingsCategoryRow(
                            destination: .appearance,
                            icon: "paintbrush.fill",
                            title: "Appearance & Theme",
                            subtitle: "\(themeManager.appearanceMode.rawValue) • \(themeManager.accentTheme.rawValue)",
                            card: card,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            border: border,
                            accent: accent
                        )

                        settingsCategoryRow(
                            destination: .calculation,
                            icon: "compass.drawing",
                            title: "Prayer Calculation Method",
                            subtitle: "\(prayerManager.authority.rawValue)\(prayerManager.useHanafiAsr ? " • Hanafi" : "")",
                            card: card,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            border: border,
                            accent: accent
                        )

                        settingsCategoryRow(
                            destination: .location,
                            icon: "location.fill",
                            title: "Location",
                            subtitle: "\(locationManager.cityName)\(locationManager.isUsingFallback ? "" : " • Live GPS")",
                            card: card,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            border: border,
                            accent: accent
                        )
                    }

                    Spacer()

                    // Version / Build Footer
                    VStack(spacing: 4) {
                        Text("Prayer & Qibla")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(primaryText.opacity(0.75))

                        Text("Version \(ThemeManager.appVersion) (Build \(ThemeManager.buildNumber))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 12)
                }
                .padding(.horizontal, 20)
            }
            .navigationBarHidden(true)
            .navigationDestination(for: SettingsSectionDestination.self) { destination in
                destinationView(
                    for: destination,
                    isDark: isDark,
                    bg: bg,
                    card: card,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    border: border,
                    accent: accent
                )
            }
        }
        .onAppear {
            handleTurnOnAndFixDeepLink()
        }
        .onChange(of: notificationManager.shouldHighlightMasterToggle) { _, shouldHighlight in
            if shouldHighlight {
                handleTurnOnAndFixDeepLink()
            }
        }
        .onDisappear {
            notificationManager.stopAudioPreview()
        }
    }

    private func handleTurnOnAndFixDeepLink() {
        if notificationManager.shouldHighlightMasterToggle {
            if navigationPath.last != .notifications {
                navigationPath = [.notifications]
            }
            Task {
                try? await Task.sleep(nanoseconds: 2_800_000_000)
                withAnimation(.easeOut(duration: 0.4)) {
                    notificationManager.shouldHighlightMasterToggle = false
                }
            }
        }
    }

    // MARK: - Root Category Card Row

    private func settingsCategoryRow(
        destination: SettingsSectionDestination,
        icon: String,
        title: String,
        subtitle: String,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        NavigationLink(value: destination) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accent.opacity(0.15))
                        .frame(width: 42, height: 42)

                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(primaryText)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(secondaryText.opacity(0.6))
            }
            .padding(16)
            .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sub-Page Router

    @ViewBuilder
    private func destinationView(
        for destination: SettingsSectionDestination,
        isDark: Bool,
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        switch destination {
        case .notifications:
            notificationsSubView(isDark: isDark, bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .athanVoice:
            athanVoiceSubView(isDark: isDark, bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .appearance:
            appearanceSubView(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .calculation:
            calculationSubView(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .location:
            locationSubView(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        }
    }

    // MARK: - 1. Notifications Sub-View (Master Toggle + Athan Voice Row & Reciters List)

    private func notificationsSubView(
        isDark: Bool,
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        ZStack {
            bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Master "Prayer Times" Toggle Card
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $notificationManager.isPrayerNotificationsEnabled) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Prayer Times")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text(
                                    notificationManager.isPrayerNotificationsEnabled
                                    ? "Per-prayer Athan and banner notifications enabled"
                                    : "All prayer notifications paused (individual prayer modes saved)"
                                )
                                .font(.caption2)
                                .foregroundStyle(secondaryText)
                            }
                        }
                        .tint(accent)
                    }
                    .padding(18)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(
                                notificationManager.shouldHighlightMasterToggle ? accent : border,
                                lineWidth: notificationManager.shouldHighlightMasterToggle ? 2.5 : 1
                            )
                    )
                    .shadow(
                        color: notificationManager.shouldHighlightMasterToggle ? accent.opacity(0.35) : .clear,
                        radius: 14
                    )

                    // Athan Voice Navigation Row
                    NavigationLink(value: SettingsSectionDestination.athanVoice) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Athan Voice")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text(notificationManager.selectedReciter.displayName)
                                    .font(.caption)
                                    .foregroundStyle(accent)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(secondaryText)
                        }
                        .padding(18)
                        .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    // Quick inline list of the 5 Athan Reciters with Play/Stop Preview
                    VStack(alignment: .leading, spacing: 10) {
                        Text("CURATED ATHAN RECITERS")
                            .font(.caption.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(secondaryText)
                            .padding(.leading, 4)

                        reciterPickerListCard(
                            isDark: isDark,
                            card: card,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            border: border,
                            accent: accent
                        )
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            notificationManager.stopAudioPreview()
        }
    }

    // MARK: - 1b. Dedicated Athan Voice Sub-View

    private func athanVoiceSubView(
        isDark: Bool,
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        ZStack {
            bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Tap the play icon to audition a 29-second Athan clip, or tap a reciter to set as your active Athan voice.")
                        .font(.caption)
                        .foregroundStyle(secondaryText)
                        .padding(.horizontal, 4)

                    reciterPickerListCard(
                        isDark: isDark,
                        card: card,
                        primaryText: primaryText,
                        secondaryText: secondaryText,
                        border: border,
                        accent: accent
                    )
                }
                .padding(20)
            }
        }
        .navigationTitle("Athan Voice")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            notificationManager.stopAudioPreview()
        }
    }

    private func reciterPickerListCard(
        isDark: Bool,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let monochromeControlColor = isDark
            ? Color(red: 0.898, green: 0.906, blue: 0.922) // #E5E7EB
            : Color.primary.opacity(0.85)

        return VStack(spacing: 6) {
            ForEach(AthanReciter.allCases) { reciter in
                let isSelected = notificationManager.selectedReciter == reciter
                let isPreviewing = notificationManager.currentlyPreviewingReciter == reciter

                HStack(spacing: 12) {
                    // Monochrome Play / Stop Preview Button
                    Button {
                        notificationManager.previewReciter(reciter)
                    } label: {
                        Image(systemName: isPreviewing ? "stop.circle.fill" : "play.circle")
                            .font(.system(size: 24, weight: .regular))
                            .foregroundStyle(monochromeControlColor)
                            .frame(width: 34, height: 34)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isPreviewing ? "Stop \(reciter.displayName) preview" : "Play \(reciter.displayName) preview")

                    // Reciter Selection Row
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            notificationManager.selectedReciter = reciter
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(reciter.displayName)
                                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(primaryText)
                                Text(reciter.originSubtitle)
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }

                            Spacer()

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.body)
                                    .foregroundStyle(accent)
                            } else {
                                Image(systemName: "circle")
                                    .font(.body)
                                    .foregroundStyle(secondaryText.opacity(0.35))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    isSelected ? accent.opacity(0.12) : .clear,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
            }
        }
        .padding(10)
        .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }

    // MARK: - 2. Appearance & Theme Sub-View

    private func appearanceSubView(
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        ZStack {
            bg.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Display Mode")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(primaryText)

                        HStack(spacing: 8) {
                            ForEach(AppearanceMode.allCases) { mode in
                                let isSelected = themeManager.appearanceMode == mode
                                Button {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        themeManager.appearanceMode = mode
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: mode.iconName)
                                            .font(.caption.weight(.semibold))
                                        Text(mode.rawValue)
                                            .font(.caption.weight(.semibold))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .foregroundStyle(isSelected ? .black : primaryText)
                                    .background(
                                        isSelected ? accent : primaryText.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider().overlay(border)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Accent Theme")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(primaryText)
                            Spacer()
                            Text(themeManager.accentTheme.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(accent)
                        }

                        HStack(spacing: 16) {
                            ForEach(AccentTheme.allCases) { theme in
                                let isSelected = themeManager.accentTheme == theme
                                Button {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        themeManager.accentTheme = theme
                                    }
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(theme.primaryColor)
                                            .frame(width: 40, height: 40)

                                        if isSelected {
                                            Circle()
                                                .stroke(primaryText, lineWidth: 2.5)
                                                .frame(width: 48, height: 48)

                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.black))
                                                .foregroundStyle(.black)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding(18)
                .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(border, lineWidth: 1)
                )

                Spacer()
            }
            .padding(20)
        }
        .navigationTitle("Appearance & Theme")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 3. Prayer Calculation Method Sub-View

    private func calculationSubView(
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        ZStack {
            bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    VStack(spacing: 6) {
                        ForEach(CalculationAuthority.allCases) { method in
                            let isSelected = prayerManager.authority == method
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    prayerManager.authority = method
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(method.rawValue)
                                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                            .foregroundStyle(primaryText)
                                        Text(method.shortLabel)
                                            .font(.caption2)
                                            .foregroundStyle(secondaryText)
                                    }
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.body)
                                            .foregroundStyle(accent)
                                    } else {
                                        Image(systemName: "circle")
                                            .font(.body)
                                            .foregroundStyle(secondaryText.opacity(0.4))
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                .background(
                                    isSelected ? accent.opacity(0.12) : .clear,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        Divider()
                            .overlay(border)
                            .padding(.vertical, 4)

                        Toggle(isOn: $prayerManager.useHanafiAsr) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hanafi Asr Calculation")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(primaryText)
                                Text("Uses later shadow ratio (2x) for Asr time")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }
                        }
                        .tint(accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                    }
                    .padding(12)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )
                }
                .padding(20)
            }
        }
        .navigationTitle("Calculation Method")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 4. Location Sub-View

    private func locationSubView(
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        ZStack {
            bg.ignoresSafeArea()

            VStack(spacing: 14) {
                VStack(spacing: 6) {
                    Button {
                        locationManager.requestAccess()
                        locationManager.startTracking()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "location.circle.fill")
                                .font(.title3)
                                .foregroundStyle(accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Use Current GPS Location")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text(String(format: "%.4f°, %.4f°", locationManager.coordinates.latitude, locationManager.coordinates.longitude))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(secondaryText)
                            }
                            Spacer()
                            if !locationManager.isUsingFallback {
                                Text("LIVE")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(accent, in: Capsule())
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)

                    Divider().overlay(border)

                    ForEach(LocationManager.presets) { preset in
                        let isSelected = locationManager.cityName == preset.name
                        Button {
                            locationManager.selectPreset(preset)
                        } label: {
                            HStack {
                                Text(preset.name)
                                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(accent)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                isSelected ? accent.opacity(0.12) : .clear,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(border, lineWidth: 1)
                )

                Spacer()
            }
            .padding(20)
        }
        .navigationTitle("Location")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#if DEBUG
#Preview {
    SettingsView()
        .environmentObject(LocationManager())
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
        .environmentObject(NotificationManager())
}
#endif
