import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var notificationManager: NotificationManager
    @Environment(\.colorScheme) private var systemScheme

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
                VStack(alignment: .leading, spacing: 22) {
                    // Header
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Settings")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(primaryText)
                        Text("Manage prayer notifications, theme, calculation method, and location")
                            .font(.caption)
                            .foregroundStyle(secondaryText)
                    }
                    .padding(.top, 8)

                    // 1. Notifications Section (Master "Prayer Times" Toggle)
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader(title: "NOTIFICATIONS", icon: "bell.badge.fill", accent: accent, secondaryText: secondaryText)

                        VStack(alignment: .leading, spacing: 12) {
                            Toggle(isOn: $notificationManager.isPrayerNotificationsEnabled) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Prayer Times")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                    Text(
                                        notificationManager.isPrayerNotificationsEnabled
                                        ? "Per-prayer Athan (Mishary Al-Afasy) and banner alerts active"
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
                    }

                    // 2. Appearance Mode (Day Mode / Night Mode / Auto) & Accent Theme
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader(title: "APPEARANCE & THEME", icon: "paintbrush.fill", accent: accent, secondaryText: secondaryText)

                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 8) {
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
                                            .padding(.vertical, 10)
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

                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Accent Theme")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                    Spacer()
                                    Text(themeManager.accentTheme.rawValue)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(accent)
                                }

                                HStack(spacing: 14) {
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
                                                    .frame(width: 38, height: 38)

                                                if isSelected {
                                                    Circle()
                                                        .stroke(primaryText, lineWidth: 2.5)
                                                        .frame(width: 46, height: 46)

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
                    }

                    // 3. Calculation Methods & Juristic School
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader(title: "PRAYER CALCULATION", icon: "compass.drawing", accent: accent, secondaryText: secondaryText)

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

                    // 4. Location Presets & GPS
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader(title: "LOCATION", icon: "location.fill", accent: accent, secondaryText: secondaryText)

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
                    }

                    // 5. Version / Build Footer
                    VStack(spacing: 4) {
                        Text("Prayer & Qibla")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(primaryText.opacity(0.75))

                        Text("Version \(ThemeManager.appVersion) (Build \(ThemeManager.buildNumber))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
        }
        .onAppear {
            if notificationManager.shouldHighlightMasterToggle {
                Task {
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    withAnimation(.easeOut(duration: 0.4)) {
                        notificationManager.shouldHighlightMasterToggle = false
                    }
                }
            }
        }
    }

    private func sectionHeader(title: String, icon: String, accent: Color, secondaryText: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(accent)
            Text(title)
                .font(.caption.weight(.bold))
                .tracking(1.1)
                .foregroundStyle(secondaryText)
        }
        .padding(.leading, 4)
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
