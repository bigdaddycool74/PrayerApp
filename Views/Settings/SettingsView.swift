import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum SettingsSectionDestination: Hashable {
    case notifications
    case athanVoice
    case liveActivity
    case quran
    case quranFont
    case quranTafsir
    case quranDownloads
    case appearance
    case calculation
    case hijriCalendar
    case location
    case backupRestore
}

struct SettingsView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var notificationManager: NotificationManager
    @EnvironmentObject private var quranManager: QuranManager
    @EnvironmentObject private var audioManager: QuranAudioManager
    @EnvironmentObject private var liveActivityManager: LiveActivityManager
    @EnvironmentObject private var ramadanFastStore: RamadanFastStore
    @Environment(\.colorScheme) private var systemScheme

    @State private var navigationPath: [SettingsSectionDestination] = []
    @State private var isShowingTajweedLegend: Bool = false
    @State private var isShowingRamadanFastSheet: Bool = false
    @State private var draftFontSize: Double = 32
    @State private var draftTranslationFontSize: Double = 15
    @State private var draftTafsirFontSize: Double = 22
    @State private var isExportingBackup: Bool = false
    @State private var isImportingBackup: Bool = false
    @State private var exportDocument: PrayerAppBackupDocument? = nil
    @State private var backupAlertTitle: String = ""
    @State private var backupAlertMessage: String = ""
    @State private var isShowingBackupAlert: Bool = false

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

                    // Clickable Category Rows
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 10) {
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
                                destination: .liveActivity,
                                icon: "platter.filled.top.iphone",
                                title: "Dynamic Island & Live Activity",
                                subtitle: liveActivityManager.isLiveActivityEnabled
                                    ? "On • \(liveActivityManager.leadMinutes)m before, \(liveActivityManager.postMinutes)m after"
                                    : "Off",
                                card: card,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                                border: border,
                                accent: accent
                            )

                            settingsCategoryRow(
                                destination: .quran,
                                icon: "book.fill",
                                title: "Quran & Audio",
                                subtitle: "\(quranManager.scriptStyle.displayName) • \(audioManager.selectedReciter.shortName)",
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
                                destination: .hijriCalendar,
                                icon: "moon.stars.fill",
                                title: "Hijri Calendar & Events",
                                subtitle: hijriSettingsSummary,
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

                            settingsCategoryRow(
                                destination: .backupRestore,
                                icon: "icloud.and.arrow.up.fill",
                                title: "Backup & Restore",
                                subtitle: "Export or import JSON via iCloud Drive / Files",
                                card: card,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                                border: border,
                                accent: accent
                            )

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
                            .padding(.top, 12)
                            .padding(.bottom, 124)
                        }
                    }
                    .contentMargins(.bottom, 36, for: .scrollContent)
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
        .sheet(isPresented: $isShowingTajweedLegend) {
            TajweedRulesLegendSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .fileExporter(
            isPresented: $isExportingBackup,
            document: exportDocument,
            contentType: .json,
            defaultFilename: BackupManager.defaultBackupFilename()
        ) { result in
            switch result {
            case .success:
                backupAlertTitle = "Backup Exported"
                backupAlertMessage = "Your PrayerApp backup JSON was saved successfully."
                isShowingBackupAlert = true
            case .failure(let error):
                backupAlertTitle = "Export Failed"
                backupAlertMessage = error.localizedDescription
                isShowingBackupAlert = true
            }
        }
        .fileImporter(
            isPresented: $isImportingBackup,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task {
                    do {
                        let summary = try await BackupManager.restoreBackup(
                            from: url,
                            prayerManager: prayerManager,
                            notificationManager: notificationManager,
                            quranManager: quranManager,
                            themeManager: themeManager,
                            liveActivityManager: liveActivityManager,
                            ramadanFastStore: ramadanFastStore
                        )
                        backupAlertTitle = "Backup Restored"
                        backupAlertMessage = "Merged \(summary.prayerDaysCount) prayer tracking days, \(summary.bookmarksCount) Quran bookmarks, and restored all settings."
                        isShowingBackupAlert = true
                    } catch {
                        backupAlertTitle = "Restore Failed"
                        backupAlertMessage = error.localizedDescription
                        isShowingBackupAlert = true
                    }
                }
            case .failure(let error):
                backupAlertTitle = "Import Failed"
                backupAlertMessage = error.localizedDescription
                isShowingBackupAlert = true
            }
        }
        .alert(backupAlertTitle, isPresented: $isShowingBackupAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(backupAlertMessage)
        }
        .sheet(isPresented: $isShowingRamadanFastSheet) {
            RamadanFastSheet()
                .environmentObject(prayerManager)
                .environmentObject(ramadanFastStore)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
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
            .padding(14)
            .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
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
        case .liveActivity:
            liveActivitySubView(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .quran:
            quranSettingsSubView(isDark: isDark, bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .quranFont:
            quranFontPresetsSubView(isDark: isDark, bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .quranTafsir:
            quranTafsirSubView(isDark: isDark, bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .quranDownloads:
            QuranOfflineDownloadsView()
        case .appearance:
            appearanceSubView(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .calculation:
            calculationSubView(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .hijriCalendar:
            hijriCalendarSubView(isDark: isDark, bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .location:
            locationSubView(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
        case .backupRestore:
            backupRestoreSubView(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)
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
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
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
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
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

    // MARK: - 1b2. Dynamic Island & Live Activity Sub-View

    private func liveActivitySubView(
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
                VStack(spacing: 16) {
                    // Master Toggle + Timing Window Steppers
                    VStack(spacing: 6) {
                        Toggle(isOn: $liveActivityManager.isLiveActivityEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Enable Live Activity Countdown")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(primaryText)
                                Text("Show a live prayer countdown on your Lock Screen & Dynamic Island")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }
                        }
                        .tint(accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)

                        Divider()
                            .overlay(border)
                            .padding(.vertical, 4)

                        // Show Before Prayer Stepper (5 to 60 min in 5 min steps)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Show Before Prayer")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text("Start countdown before prayer arrives")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }

                            Spacer()

                            HStack(spacing: 10) {
                                Button {
                                    withAnimation(.snappy(duration: 0.18)) {
                                        liveActivityManager.leadMinutes = max(5, liveActivityManager.leadMinutes - 5)
                                    }
                                } label: {
                                    Image(systemName: "minus")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(liveActivityManager.leadMinutes <= 5 ? secondaryText.opacity(0.35) : primaryText)
                                        .frame(width: 32, height: 32)
                                        .background(primaryText.opacity(0.07), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .disabled(liveActivityManager.leadMinutes <= 5)

                                Text("\(liveActivityManager.leadMinutes) min")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(accent)
                                    .frame(minWidth: 50)
                                    .contentTransition(.numericText())

                                Button {
                                    withAnimation(.snappy(duration: 0.18)) {
                                        liveActivityManager.leadMinutes = min(60, liveActivityManager.leadMinutes + 5)
                                    }
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(liveActivityManager.leadMinutes >= 60 ? secondaryText.opacity(0.35) : primaryText)
                                        .frame(width: 32, height: 32)
                                        .background(primaryText.opacity(0.07), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .disabled(liveActivityManager.leadMinutes >= 60)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .disabled(!liveActivityManager.isLiveActivityEnabled)
                        .opacity(liveActivityManager.isLiveActivityEnabled ? 1.0 : 0.45)

                        Divider()
                            .overlay(border)
                            .padding(.vertical, 2)

                        // Hide After Prayer Stepper (0 to 30 min in 5 min steps)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hide After Prayer")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text("Auto-dismiss after prayer time arrives")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }

                            Spacer()

                            HStack(spacing: 10) {
                                Button {
                                    withAnimation(.snappy(duration: 0.18)) {
                                        liveActivityManager.postMinutes = max(0, liveActivityManager.postMinutes - 5)
                                    }
                                } label: {
                                    Image(systemName: "minus")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(liveActivityManager.postMinutes <= 0 ? secondaryText.opacity(0.35) : primaryText)
                                        .frame(width: 32, height: 32)
                                        .background(primaryText.opacity(0.07), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .disabled(liveActivityManager.postMinutes <= 0)

                                Text("\(liveActivityManager.postMinutes) min")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(accent)
                                    .frame(minWidth: 50)
                                    .contentTransition(.numericText())

                                Button {
                                    withAnimation(.snappy(duration: 0.18)) {
                                        liveActivityManager.postMinutes = min(30, liveActivityManager.postMinutes + 5)
                                    }
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(liveActivityManager.postMinutes >= 30 ? secondaryText.opacity(0.35) : primaryText)
                                        .frame(width: 32, height: 32)
                                        .background(primaryText.opacity(0.07), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .disabled(liveActivityManager.postMinutes >= 30)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .disabled(!liveActivityManager.isLiveActivityEnabled)
                        .opacity(liveActivityManager.isLiveActivityEnabled ? 1.0 : 0.45)
                    }
                    .padding(12)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                    // Compact "Preview on Lock Screen" / "Stop Live Activity Preview" Card
                    VStack(alignment: .leading, spacing: 10) {
                        if liveActivityManager.hasActiveActivity {
                            Button {
                                liveActivityManager.stopPreview()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.subheadline.weight(.bold))
                                    Text("Stop Live Activity Preview")
                                        .font(.subheadline.weight(.bold))
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                liveActivityManager.startPreview(
                                    prayerManager: prayerManager,
                                    locationManager: locationManager
                                )
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "lock.iphone")
                                        .font(.subheadline.weight(.bold))
                                    Text("Preview on Lock Screen")
                                        .font(.subheadline.weight(.bold))
                                }
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }

                        if let status = liveActivityManager.statusMessage {
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(secondaryText)
                                .multilineTextAlignment(.leading)
                        } else {
                            Text("Starts a live preview for the upcoming prayer so you can lock your iPhone and verify the Lock Screen banner & Dynamic Island right away.")
                                .font(.caption2)
                                .foregroundStyle(secondaryText)
                        }
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
            }
        }
        .onAppear {
            liveActivityManager.refreshActiveState()
        }
        .navigationTitle("Dynamic Island & Live Activity")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 1c. Quran & Audio Settings Sub-View

    private func quranSettingsSubView(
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
                VStack(alignment: .leading, spacing: 16) {
                    // Font & Script Picker + Tajweed Legend
                    VStack(spacing: 0) {
                        NavigationLink(value: SettingsSectionDestination.quranFont) {
                            HStack {
                                Label("Quran Font & Script", systemImage: "textformat")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Text(quranManager.scriptStyle.displayName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(secondaryText)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(border).padding(.horizontal, 16)

                        NavigationLink(value: SettingsSectionDestination.quranTafsir) {
                            HStack {
                                Label("Tafsir", systemImage: "text.book.closed.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Text(quranManager.selectedTafsir.shortName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(quranManager.selectedTafsir == .none ? secondaryText : accent)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(secondaryText)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(border).padding(.horizontal, 16)

                        Button {
                            isShowingTajweedLegend = true
                        } label: {
                            HStack {
                                Label("Tajweed Rules", systemImage: "paintpalette.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Text("Show")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(secondaryText)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(secondaryText)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.plain)
                    }
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))

                    // Live Font Size Slider Card (120fps local draft state — commits cleanly on release)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Font Size")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text("\(Int(draftFontSize)) pt")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(secondaryText)
                            }

                            Spacer()

                            Text("سُورَةُ")
                                .font(quranManager.scriptStyle.swiftUIFont(size: CGFloat(draftFontSize)))
                                .foregroundStyle(primaryText)
                                .frame(minHeight: 54)
                        }

                        Slider(
                            value: $draftFontSize,
                            in: 20...48,
                            step: 1,
                            onEditingChanged: { editing in
                                if !editing {
                                    quranManager.fontSize = draftFontSize
                                }
                            }
                        )
                        .tint(accent)
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))
                    .onAppear {
                        draftFontSize = quranManager.fontSize
                    }
                    .onChange(of: quranManager.fontSize) { _, newVal in
                        if abs(draftFontSize - newVal) >= 0.5 {
                            draftFontSize = newVal
                        }
                    }

                    // Translation & Transliteration (4 Options + Text Size Slider)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Translation & Transliteration")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(primaryText)

                        VStack(spacing: 6) {
                            ForEach(QuranTranslationDisplayMode.allCases) { mode in
                                let isSelected = quranManager.translationDisplayMode == mode
                                Button {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        quranManager.translationDisplayMode = mode
                                    }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(mode.displayName)
                                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                                .foregroundStyle(primaryText)
                                            Text(mode.subtitle)
                                                .font(.caption2)
                                                .foregroundStyle(secondaryText)
                                        }
                                        Spacer()
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isSelected ? accent : secondaryText.opacity(0.35))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .background(
                                        isSelected ? accent.opacity(0.12) : .clear,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Divider().overlay(border)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Translation & Transliteration Size")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Text("\(Int(draftTranslationFontSize)) pt")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(accent)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("Alhamdu lillaahi Rabbil 'aalameen")
                                    .font(.system(size: CGFloat(draftTranslationFontSize)).italic())
                                    .foregroundStyle(isDark ? accent.opacity(0.92) : primaryText.opacity(0.86))
                                Text("[All] praise is [due] to Allah, Lord of the worlds")
                                    .font(.system(size: CGFloat(draftTranslationFontSize)))
                                    .foregroundStyle(isDark ? secondaryText : primaryText.opacity(0.76))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(primaryText.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                            Slider(
                                value: $draftTranslationFontSize,
                                in: 12...28,
                                step: 1,
                                onEditingChanged: { editing in
                                    if !editing {
                                        quranManager.translationFontSize = draftTranslationFontSize
                                    }
                                }
                            )
                            .tint(accent)
                        }
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))
                    .onAppear {
                        draftTranslationFontSize = quranManager.translationFontSize
                    }
                    .onChange(of: quranManager.translationFontSize) { _, newVal in
                        if abs(draftTranslationFontSize - newVal) >= 0.5 {
                            draftTranslationFontSize = newVal
                        }
                    }

                    // Tafsir Text Size Slider Card (120fps local draft state)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tafsir Text Size")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text("\(Int(draftTafsirFontSize)) pt • \(quranManager.selectedTafsir.shortName)")
                                    .font(.caption2.weight(.medium).monospacedDigit())
                                    .foregroundStyle(isDark ? secondaryText : primaryText.opacity(0.72))
                            }
                            Spacer()
                            NavigationLink(value: SettingsSectionDestination.quranTafsir) {
                                Text("Change")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                            }
                            .buttonStyle(.plain)
                        }

                        Text(
                            quranManager.selectedTafsir.isRTL || quranManager.selectedTafsir == .none
                                ? "إن الله تعالى لا يستحيي من الحق أن يذكر شيئًا ما"
                                : "Indeed, Allah is not timid to present an example..."
                        )
                        .font(.system(size: CGFloat(draftTafsirFontSize)))
                        .foregroundStyle(primaryText.opacity(0.9))
                        .multilineTextAlignment((quranManager.selectedTafsir.isRTL || quranManager.selectedTafsir == .none) ? .trailing : .leading)
                        .frame(maxWidth: .infinity, alignment: (quranManager.selectedTafsir.isRTL || quranManager.selectedTafsir == .none) ? .trailing : .leading)
                        .padding(10)
                        .background(primaryText.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Slider(
                            value: $draftTafsirFontSize,
                            in: 14...34,
                            step: 1,
                            onEditingChanged: { editing in
                                if !editing {
                                    quranManager.tafsirFontSize = draftTafsirFontSize
                                }
                            }
                        )
                        .tint(accent)
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))
                    .onAppear {
                        draftTafsirFontSize = quranManager.tafsirFontSize
                    }
                    .onChange(of: quranManager.tafsirFontSize) { _, newVal in
                        if abs(draftTafsirFontSize - newVal) >= 0.5 {
                            draftTafsirFontSize = newVal
                        }
                    }

                    // Reading Layout & Display Toggles
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Reading Layout")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(primaryText)

                        Picker("Layout", selection: $quranManager.readingLayout) {
                            ForEach(QuranReadingLayout.allCases) { layout in
                                Text(layout.displayName).tag(layout)
                            }
                        }
                        .pickerStyle(.segmented)

                        Divider().overlay(border)

                        Toggle("Line Separators", isOn: $quranManager.showLineSeparators).tint(accent)
                        Toggle("Page Numbers", isOn: $quranManager.showPageNumbers).tint(accent)
                        Toggle("Show Hizb & Sajda Info", isOn: $quranManager.showHizbInfo).tint(accent)
                        Toggle("Disable Standby While Reading", isOn: $quranManager.disableStandbyWhileReading).tint(accent)
                        Toggle("Background Audio", isOn: $audioManager.backgroundAudioEnabled).tint(accent)

                        Divider().overlay(border)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Auto-Scroll Speed")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(primaryText)
                                Text("Lower minutes = faster scrolling")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }
                            Spacer()
                            Stepper(
                                "\(Int(quranManager.minutesPerJuz)) min/juz",
                                value: $quranManager.minutesPerJuz,
                                in: 5...120,
                                step: 1
                            )
                            .labelsHidden()
                            Text("\(Int(quranManager.minutesPerJuz)) min/juz")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(accent)
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(primaryText)
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))

                    // 5 Curated Quran Audio Reciters
                    VStack(alignment: .leading, spacing: 10) {
                        Text("QURAN AUDIO RECITERS")
                            .font(.caption.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(secondaryText)
                            .padding(.leading, 4)

                        VStack(spacing: 6) {
                            ForEach(QuranReciter.allCases) { reciter in
                                let isSelected = audioManager.selectedReciter == reciter
                                Button {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        audioManager.switchReciter(reciter)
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
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isSelected ? accent : secondaryText.opacity(0.35))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(
                                        isSelected ? accent.opacity(0.12) : .clear,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                        .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))
                    }

                    // Offline Downloads Sub-Page Link
                    NavigationLink(value: SettingsSectionDestination.quranDownloads) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Offline Audio Downloads")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text("\(audioManager.downloadedSurahs.count) surahs cached • \(QuranAudioManager.formatBytes(audioManager.totalDownloadedBytes))")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(secondaryText)
                        }
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
            }
            .contentMargins(.bottom, 36, for: .scrollContent)
            .clipped()
        }
        .navigationTitle("Quran & Audio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(bg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    // MARK: - 1d. Quran Font & Script Presets Sub-View (4 Cards Like Screen 1)

    private func quranFontPresetsSubView(
        isDark: Bool,
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let baseUIColor: UIColor = isDark ? .white : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        let sampleTajweed = "مِلَّةَ [q[إِبْ]رَ[n[ـٰ]هِ[p[ي]مَ حَنِيفًا"
        let samplePlain = "مِلَّةَ إِبْرَٰهِيمَ حَنِيفًا"
        let sampleIndoPak = "مِلَّةَ اِبۡرٰهِيۡمَ حَنِيۡفًا"

        return ZStack {
            bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(spacing: 10) {
                        ForEach(QuranScriptStyle.allCases) { style in
                            let isSelected = quranManager.scriptStyle == style
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    quranManager.scriptStyle = style
                                }
                            } label: {
                                HStack(spacing: 14) {
                                    // Live Arabic Sample Preview Box
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(isDark ? Color.black.opacity(0.65) : Color.black.opacity(0.05))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .stroke(isSelected ? accent.opacity(0.7) : border, lineWidth: 1)
                                            )

                                        if style == .mushafTajweed || (style == .uthmanic && quranManager.uthmanicTajweedEnabled) {
                                            Text(TajweedParser.swiftUIAttributedString(
                                                from: sampleTajweed,
                                                font: style.uiFont(size: 19),
                                                baseColor: baseUIColor,
                                                isDark: isDark
                                            ))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                            .padding(.horizontal, 8)
                                        } else {
                                            Text(style == .indopak ? sampleIndoPak : samplePlain)
                                                .font(style.swiftUIFont(size: 19))
                                                .foregroundStyle(primaryText)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.75)
                                                .padding(.horizontal, 8)
                                        }
                                    }
                                    .frame(width: 126, height: 58)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(style.displayName)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(primaryText)
                                        Text(style.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(secondaryText)
                                    }

                                    Spacer()

                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(accent)
                                    }
                                }
                                .padding(12)
                                .background(
                                    isSelected ? accent.opacity(0.14) : card,
                                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(isSelected ? accent.opacity(0.55) : border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Tajweed Color Toggle — Available ONLY for Uthmanic (Indopak does not support Tajweed)
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: $quranManager.uthmanicTajweedEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tajweed Colors on Uthmanic")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(quranManager.scriptStyle.supportsTajweedToggle ? primaryText : secondaryText)
                                Text(
                                    quranManager.scriptStyle == .indopak
                                    ? "Tajweed color coding is only available for Uthmanic and Mushaf Tajweed scripts."
                                    : quranManager.scriptStyle == .mushafTajweed
                                    ? "Always active with Mushaf Tajweed."
                                    : quranManager.scriptStyle == .mushaf
                                    ? "Switch to Mushaf Tajweed or Uthmanic to enable Tajweed colors."
                                    : "Color-code Tajweed rules using the Uthmanic Arabic font."
                                )
                                .font(.caption2)
                                .foregroundStyle(secondaryText)
                            }
                        }
                        .tint(accent)
                        .disabled(!quranManager.scriptStyle.supportsTajweedToggle)
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
            }
        }
        .navigationTitle("Quran Font")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 1e. Tafsir Picker & Text Size Sub-View (Screen 1 -> Al-Moyasar, Sahih, Ibn Katheer, As-Sa'di, Hide)

    private func quranTafsirSubView(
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
                VStack(alignment: .leading, spacing: 16) {
                    Text("Choose a Tafsir to display in a resizable split pane at the bottom of the Quran reader. Drag the wave handle up or down to adjust its height.")
                        .font(.caption)
                        .foregroundStyle(secondaryText)
                        .padding(.horizontal, 4)

                    VStack(spacing: 8) {
                        ForEach(QuranTafsirSource.allCases) { source in
                            let isSelected = quranManager.selectedTafsir == source
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    quranManager.selectedTafsir = source
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 8) {
                                            Text(source.displayName)
                                                .font(.subheadline.weight(isSelected ? .bold : .semibold))
                                                .foregroundStyle(primaryText)

                                            if !source.badgeTitle.isEmpty {
                                                Text(source.badgeTitle)
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(isSelected ? accent : secondaryText)
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 2)
                                                    .background(
                                                        (isSelected ? accent : primaryText).opacity(0.10),
                                                        in: Capsule()
                                                    )
                                            }
                                        }
                                        Text(source.subtitle)
                                            .font(.caption2)
                                            .foregroundStyle(secondaryText)
                                    }

                                    Spacer()

                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.body)
                                        .foregroundStyle(isSelected ? accent : secondaryText.opacity(0.35))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(
                                    isSelected ? accent.opacity(0.13) : .clear,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(10)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))

                    // Tafsir Font Size Slider inside Tafsir picker for instant convenience
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Tafsir Text Size")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(primaryText)
                            Spacer()
                            Text("\(Int(draftTafsirFontSize)) pt")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(accent)
                        }

                        Text(
                            quranManager.selectedTafsir.isRTL || quranManager.selectedTafsir == .none
                                ? "إن الله تعالى لا يستحيي من الحق أن يذكر شيئًا ما، قلَّ أو كثر"
                                : "Indeed, Allah is not timid to present an example — that of a mosquito or what is smaller than it."
                        )
                        .font(.system(size: CGFloat(draftTafsirFontSize)))
                        .foregroundStyle(primaryText.opacity(0.92))
                        .multilineTextAlignment((quranManager.selectedTafsir.isRTL || quranManager.selectedTafsir == .none) ? .trailing : .leading)
                        .frame(maxWidth: .infinity, alignment: (quranManager.selectedTafsir.isRTL || quranManager.selectedTafsir == .none) ? .trailing : .leading)
                        .padding(12)
                        .background(primaryText.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Slider(
                            value: $draftTafsirFontSize,
                            in: 14...34,
                            step: 1,
                            onEditingChanged: { editing in
                                if !editing {
                                    quranManager.tafsirFontSize = draftTafsirFontSize
                                }
                            }
                        )
                        .tint(accent)
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))
                    .onAppear {
                        draftTafsirFontSize = quranManager.tafsirFontSize
                    }
                    .onChange(of: quranManager.tafsirFontSize) { _, newVal in
                        if abs(draftTafsirFontSize - newVal) >= 0.5 {
                            draftTafsirFontSize = newVal
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
            }
            .contentMargins(.bottom, 36, for: .scrollContent)
        }
        .navigationTitle("Tafsir")
        .navigationBarTitleDisplayMode(.inline)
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

                        HStack(spacing: 0) {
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
                                    .frame(width: 50, height: 50)
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 6)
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
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 124)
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
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
            }
        }
        .navigationTitle("Calculation Method")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 3b. Hijri Calendar & Events Sub-View

    private var hijriSettingsSummary: String {
        let offsetPart: String
        if prayerManager.hijriDayOffset == 0 {
            offsetPart = "Standard"
        } else {
            let sign = prayerManager.hijriDayOffset > 0 ? "+" : ""
            let unit = abs(prayerManager.hijriDayOffset) == 1 ? "day" : "days"
            offsetPart = "\(sign)\(prayerManager.hijriDayOffset) \(unit)"
        }
        let qadaPart = ramadanFastStore.qadaRemainingCount > 0
            ? " • \(ramadanFastStore.qadaRemainingCount) Qada"
            : ""
        return "\(offsetPart) • Badges \(prayerManager.showHijriEventBadges ? "On" : "Off")\(qadaPart)"
    }

    private func hijriCalendarSubView(
        isDark: Bool,
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let offset = prayerManager.hijriDayOffset
        let offsetLabel: String = {
            if offset == 0 { return "0 days" }
            let sign = offset > 0 ? "+" : ""
            return "\(sign)\(offset) \(abs(offset) == 1 ? "day" : "days")"
        }()

        return ZStack {
            bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Card 0: Year-Round Ramadan & Qada Tracker Row
                    Button {
                        isShowingRamadanFastSheet = true
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(red: 0.831, green: 0.686, blue: 0.216).opacity(isDark ? 0.18 : 0.14))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "moon.stars.fill")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(Color(red: 0.831, green: 0.686, blue: 0.216))
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Ramadan & Qada Tracker")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(primaryText)
                                Text("Review Ramadan logs & track make-up fasts year-round")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                                    .lineLimit(2)
                            }

                            Spacer(minLength: 6)

                            if ramadanFastStore.qadaRemainingCount > 0 {
                                Text("\(ramadanFastStore.qadaRemainingCount) Qada")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Color(red: 0.961, green: 0.620, blue: 0.043))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        Color(red: 0.961, green: 0.620, blue: 0.043).opacity(isDark ? 0.18 : 0.14),
                                        in: Capsule()
                                    )
                                    .fixedSize()
                            }

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(secondaryText.opacity(0.65))
                        }
                        .padding(14)
                        .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    // Card 1: Moon-Sighting Offset Stepper (-2 to +2) + Live Preview
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Hijri Moon-Sighting Offset")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(primaryText)
                                Text("Adjust the Hijri date by -2 to +2 days to match local moon sighting.")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }
                            Spacer()
                            if offset != 0 {
                                Button("Reset") {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        prayerManager.hijriDayOffset = 0
                                    }
                                }
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(accent.opacity(0.14), in: Capsule())
                                .buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 12) {
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    prayerManager.hijriDayOffset = max(-2, prayerManager.hijriDayOffset - 1)
                                }
                            } label: {
                                Image(systemName: "minus")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(offset <= -2 ? secondaryText.opacity(0.35) : primaryText)
                                    .frame(width: 44, height: 38)
                                    .background(primaryText.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(offset <= -2)

                            VStack(spacing: 2) {
                                Text(offsetLabel)
                                    .font(.headline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(offset == 0 ? primaryText : accent)
                                    .contentTransition(.numericText())

                                Text(prayerManager.formattedHijriDate(for: Date()))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(secondaryText)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .frame(maxWidth: .infinity)

                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    prayerManager.hijriDayOffset = min(2, prayerManager.hijriDayOffset + 1)
                                }
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(offset >= 2 ? secondaryText.opacity(0.35) : primaryText)
                                    .frame(width: 44, height: 38)
                                    .background(primaryText.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(offset >= 2)
                        }
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                    // Card 2: Master + Granular Hijri Event Toggles
                    VStack(spacing: 6) {
                        Toggle(isOn: $prayerManager.showHijriEventBadges) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Show Hijri Event Badges")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(primaryText)
                                Text("Highlight Islamic events on the Prayer tab and Date Picker")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }
                        }
                        .tint(accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)

                        Divider()
                            .overlay(border)
                            .padding(.vertical, 4)

                        Group {
                            hijriEventToggleRow(
                                title: "Eid al-Fitr & Eid al-Adha",
                                subtitle: "1 Shawwal; 10–13 Dhul Hijjah",
                                category: .eid,
                                isOn: $prayerManager.showEventEid,
                                isDark: isDark,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                                accent: accent
                            )

                            hijriEventToggleRow(
                                title: "Day of Arafah",
                                subtitle: "9 Dhul Hijjah",
                                category: .arafah,
                                isOn: $prayerManager.showEventArafah,
                                isDark: isDark,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                                accent: accent
                            )

                            hijriEventToggleRow(
                                title: "Ramadan & Last 10 Nights",
                                subtitle: "1–30 Ramadan",
                                category: .ramadan,
                                isOn: $prayerManager.showEventRamadan,
                                isDark: isDark,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                                accent: accent
                            )

                            hijriEventToggleRow(
                                title: "White Days (Ayyam al-Beed)",
                                subtitle: "13, 14, 15 of each Hijri month outside Ramadan",
                                category: .whiteDays,
                                isOn: $prayerManager.showEventWhiteDays,
                                isDark: isDark,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                                accent: accent
                            )

                            hijriEventToggleRow(
                                title: "Monday & Thursday Sunnah Fasts",
                                subtitle: "Mondays & Thursdays outside Ramadan & Eid",
                                category: .monThuFast,
                                isOn: $prayerManager.showEventMonThuFasts,
                                isDark: isDark,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                                accent: accent
                            )

                            hijriEventToggleRow(
                                title: "Islamic New Year & Ashura",
                                subtitle: "1 Muharram & 9–10 Muharram",
                                category: .newYearAshura,
                                isOn: $prayerManager.showEventNewYearAshura,
                                isDark: isDark,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                                accent: accent
                            )
                        }
                        .disabled(!prayerManager.showHijriEventBadges)
                        .opacity(prayerManager.showHijriEventBadges ? 1.0 : 0.45)
                    }
                    .padding(12)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                    // Card 3: Friday (Jumu'ah) Mode & Surah Al-Kahf Shortcut
                    VStack(spacing: 6) {
                        Toggle(isOn: $prayerManager.showJumuahOnFridays) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Jumu'ah Label on Fridays")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text("Display Jumu'ah instead of Dhuhr on Prayer tab and widgets")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }
                        }
                        .tint(accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)

                        Divider()
                            .overlay(border)
                            .padding(.vertical, 2)

                        Toggle(isOn: $prayerManager.showAlKahfFridayShortcut) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Surah Al-Kahf Friday Shortcut")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text("Show one-tap Surah Al-Kahf shortcut on Fridays")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                            }
                        }
                        .tint(accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }
                    .padding(12)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
            }
            .contentMargins(.bottom, 36, for: .scrollContent)
        }
        .navigationTitle("Hijri Calendar & Events")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func hijriEventToggleRow(
        title: String,
        subtitle: String,
        category: HijriEventCategory,
        isOn: Binding<Bool>,
        isDark: Bool,
        primaryText: Color,
        secondaryText: Color,
        accent: Color
    ) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                Circle()
                    .fill(
                        category == .eid
                            ? AnyShapeStyle(LinearGradient(colors: [category.primaryColor, category.secondaryColor], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(category.badgeTextColor(isDark: isDark))
                    )
                    .frame(width: 9, height: 9)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(primaryText)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(secondaryText)
                }
            }
        }
        .tint(accent)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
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
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 124)
        }
        .navigationTitle("Location")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 5. Backup & Restore Sub-View

    private func backupRestoreSubView(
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
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Offline JSON Backup")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(primaryText)
                            Text("Save a human-readable JSON backup to iCloud Drive or Files containing your prayer completion history, Quran bookmarks, Last Read, Daily Wird & Khatmah streak, Adhkar progress, and all app settings.")
                                .font(.caption)
                                .foregroundStyle(secondaryText)
                                .lineSpacing(2)
                        }

                        Button {
                            do {
                                exportDocument = try BackupManager.makeExportDocument(
                                    quranManager: quranManager,
                                    notificationManager: notificationManager
                                )
                                isExportingBackup = true
                            } catch {
                                backupAlertTitle = "Export Failed"
                                backupAlertMessage = error.localizedDescription
                                isShowingBackupAlert = true
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.subheadline.weight(.bold))
                                Text("Export Backup (iCloud Drive / Files)")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            isImportingBackup = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.down")
                                    .font(.subheadline.weight(.bold))
                                Text("Import Backup")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(primaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(primaryText.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(18)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
            }
        }
        .navigationTitle("Backup & Restore")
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
        .environmentObject(QuranManager())
        .environmentObject(QuranAudioManager())
        .environmentObject(LiveActivityManager())
        .environmentObject(RamadanFastStore())
}
#endif
