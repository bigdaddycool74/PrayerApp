import Foundation
import UserNotifications
import AVFoundation
import Combine
import SwiftUI

/// Per-prayer notification mode with monochrome icon hierarchy.
enum PrayerNotificationMode: String, CaseIterable, Identifiable, Codable {
    case silent = "silent"
    case banner = "banner"
    case athan = "athan"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .silent: return "Silent"
        case .banner: return "Notification"
        case .athan: return "Athan"
        }
    }

    func subtitle(reciterName: String) -> String {
        switch self {
        case .silent: return "No visual banner or sound"
        case .banner: return "iOS banner notification only"
        case .athan: return "Banner + \(reciterName) Adhan"
        }
    }

    var systemIcon: String {
        switch self {
        case .silent: return "bell.slash"
        case .banner: return "bell.fill"
        case .athan: return "speaker.wave.3.fill"
        }
    }

    /// Strict monochrome neutral/grey color hierarchy (no bright colors).
    func monochromeColor(isDark: Bool) -> Color {
        switch self {
        case .silent:
            // #525866 / secondary.opacity(0.45)
            return isDark
                ? Color(red: 0.322, green: 0.345, blue: 0.400)
                : Color.secondary.opacity(0.45)
        case .banner:
            // #9CA3AF / primary.opacity(0.75)
            return isDark
                ? Color(red: 0.612, green: 0.639, blue: 0.686)
                : Color.primary.opacity(0.75)
        case .athan:
            // #E5E7EB / primary
            return isDark
                ? Color(red: 0.898, green: 0.906, blue: 0.922)
                : Color.primary
        }
    }

    /// Disabled monochrome deep charcoal grey (#3E434E / secondary.opacity(0.35))
    static func disabledMonochromeColor(isDark: Bool) -> Color {
        isDark
            ? Color(red: 0.243, green: 0.263, blue: 0.306)
            : Color.secondary.opacity(0.35)
    }
}

/// Manages local iOS prayer notifications (`UNUserNotificationCenter`), per-prayer notification modes,
/// master toggle state, 5 curated Athan reciter voices, in-app `AVAudioPlayer` auditioning,
/// and 9-day rolling notification scheduling.
@MainActor
final class NotificationManager: NSObject, ObservableObject {
    // MARK: - Published State

    /// Master switch for Prayer Times notifications (persisted in UserDefaults, default true).
    @Published var isPrayerNotificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isPrayerNotificationsEnabled, forKey: masterEnabledKey)
            if isPrayerNotificationsEnabled {
                requestAuthorizationAndReschedule()
            } else {
                stopAudioPreview()
                cancelAllPendingPrayerNotifications()
            }
        }
    }

    /// Persisted reciter ID (`"mishary"`, `"makkah"`, `"madinah"`, `"alaqsa"`, `"abdulbasit"`).
    @Published var selectedAthanReciterID: String {
        didSet {
            UserDefaults.standard.set(selectedAthanReciterID, forKey: selectedReciterKey)
            Task {
                await rescheduleNotifications()
            }
        }
    }

    /// Strongly-typed active Athan reciter.
    var selectedReciter: AthanReciter {
        get { AthanReciter(rawValue: selectedAthanReciterID) ?? .mishary }
        set { selectedAthanReciterID = newValue.rawValue }
    }

    /// Currently playing reciter preview in Settings (nil when stopped).
    @Published private(set) var currentlyPreviewingReciter: AthanReciter?

    /// Per-prayer notification mode dictionary keyed by `PrayerSlot.rawValue`.
    @Published private(set) var modesByPrayer: [String: PrayerNotificationMode] = [:]

    /// Visual highlight pulse trigger when navigating to Settings via "Turn On & Fix".
    @Published var shouldHighlightMasterToggle: Bool = false

    // MARK: - Constants & Private Properties

    private let masterEnabledKey = "prayer_notifications_master_enabled_v1"
    private let selectedReciterKey = "prayer_notifications_selected_reciter_v1"
    private let modesStorageKey = "prayer_notifications_modes_v1"
    private let notificationPrefix = "com.prayerqibla.schedule."
    private let rollingDaysToSchedule = 9
    private weak var observedPrayerManager: PrayerManager?
    private var cancellables = Set<AnyCancellable>()
    private var audioPlayer: AVAudioPlayer?
    private var quranAudioObserver: NSObjectProtocol?

    // MARK: - Initialization

    override init() {
        if UserDefaults.standard.object(forKey: masterEnabledKey) == nil {
            self.isPrayerNotificationsEnabled = true
        } else {
            self.isPrayerNotificationsEnabled = UserDefaults.standard.bool(forKey: masterEnabledKey)
        }

        let savedReciter = UserDefaults.standard.string(forKey: selectedReciterKey) ?? AthanReciter.mishary.rawValue
        self.selectedAthanReciterID = AthanReciter(rawValue: savedReciter)?.rawValue ?? AthanReciter.mishary.rawValue

        super.init()
        loadSavedModes()

        quranAudioObserver = NotificationCenter.default.addObserver(
            forName: QuranAudioManager.quranAudioWillStartNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.stopAudioPreview()
            }
        }
    }

    deinit {
        if let quranAudioObserver {
            NotificationCenter.default.removeObserver(quranAudioObserver)
        }
    }

    // MARK: - In-App Athan Audio Preview (`AVAudioPlayer`)

    /// Toggles playback preview of the given reciter's bundled `.caf` audio file.
    func previewReciter(_ reciter: AthanReciter) {
        if currentlyPreviewingReciter == reciter {
            stopAudioPreview()
            return
        }

        stopAudioPreview()
        NotificationCenter.default.post(name: QuranAudioManager.athanPreviewWillStartNotification, object: nil)

        guard let url = Bundle.main.url(forResource: reciter.resourceBaseName, withExtension: "caf") else {
            return
        }

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.prepareToPlay()
            player.play()
            self.audioPlayer = player
            self.currentlyPreviewingReciter = reciter
        } catch {
            self.currentlyPreviewingReciter = nil
        }
    }

    func stopAudioPreview() {
        audioPlayer?.stop()
        audioPlayer = nil
        currentlyPreviewingReciter = nil
    }

    // MARK: - Binding to PrayerManager

    func bind(to prayerManager: PrayerManager) {
        self.observedPrayerManager = prayerManager
        cancellables.removeAll()

        Publishers.CombineLatest(prayerManager.$authority, prayerManager.$useHanafiAsr)
            .dropFirst()
            .sink { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    await self?.rescheduleNotifications()
                }
            }
            .store(in: &cancellables)

        if isPrayerNotificationsEnabled {
            requestAuthorizationAndReschedule()
        }
    }

    // MARK: - Per-Prayer Mode Accessors

    func mode(for slot: PrayerSlot) -> PrayerNotificationMode {
        if let saved = modesByPrayer[slot.rawValue] {
            return saved
        }
        return slot == .sunrise ? .silent : .athan
    }

    func setMode(_ newMode: PrayerNotificationMode, for slot: PrayerSlot) {
        modesByPrayer[slot.rawValue] = newMode
        saveModes()
        Task {
            await rescheduleNotifications()
        }
    }

    /// Restores notification preferences from an imported JSON backup.
    func restoreFromBackup(
        isEnabled: Bool,
        reciterID: String,
        modesRaw: [String: String]
    ) {
        for slot in PrayerSlot.allCases {
            if let rawVal = modesRaw[slot.rawValue],
               let parsed = PrayerNotificationMode(rawValue: rawVal) {
                modesByPrayer[slot.rawValue] = parsed
            }
        }
        saveModes()
        if AthanReciter(rawValue: reciterID) != nil {
            selectedAthanReciterID = reciterID
        }
        isPrayerNotificationsEnabled = isEnabled
    }

    private func loadSavedModes() {
        if let rawDict = UserDefaults.standard.dictionary(forKey: modesStorageKey) as? [String: String] {
            var loaded: [String: PrayerNotificationMode] = [:]
            for slot in PrayerSlot.allCases {
                if let rawVal = rawDict[slot.rawValue],
                   let mode = PrayerNotificationMode(rawValue: rawVal) {
                    loaded[slot.rawValue] = mode
                } else {
                    loaded[slot.rawValue] = (slot == .sunrise) ? .silent : .athan
                }
            }
            modesByPrayer = loaded
        } else {
            var defaults: [String: PrayerNotificationMode] = [:]
            for slot in PrayerSlot.allCases {
                defaults[slot.rawValue] = (slot == .sunrise) ? .silent : .athan
            }
            modesByPrayer = defaults
            saveModes()
        }
    }

    private func saveModes() {
        var rawDict: [String: String] = [:]
        for (k, v) in modesByPrayer {
            rawDict[k] = v.rawValue
        }
        UserDefaults.standard.set(rawDict, forKey: modesStorageKey)
    }

    // MARK: - Authorization & Scheduling

    func requestAuthorizationAndReschedule() {
        Task {
            let center = UNUserNotificationCenter.current()
            if let granted = try? await center.requestAuthorization(options: [.alert, .sound, .badge]),
               granted {
                await rescheduleNotifications()
            }
        }
    }

    private func cancelAllPendingPrayerNotifications() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    /// Schedules local `UNCalendarNotificationTrigger` notifications for the next 9 days
    /// using the active `selectedReciter.cafFilename` for any prayer set to `.athan`.
    func rescheduleNotifications() async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        guard isPrayerNotificationsEnabled,
              let prayerManager = observedPrayerManager else {
            return
        }

        let now = Date()
        let calendar = prayerManager.gregorianCalendar
        let activeCafFile = selectedReciter.cafFilename

        for dayOffset in 0..<rollingDaysToSchedule {
            guard let targetDate = calendar.date(byAdding: .day, value: dayOffset, to: now) else {
                continue
            }

            let items = prayerManager.scheduleItems(for: targetDate)
            let dayString = prayerManager.dateKey(for: targetDate)

            for item in items {
                let slotMode = mode(for: item.slot)
                guard slotMode != .silent, item.time > now else {
                    continue
                }

                let content = UNMutableNotificationContent()
                if item.slot == .sunrise {
                    content.title = "Sunrise"
                    content.body = "The sun has risen (\(prayerManager.formattedTime(item.time)))."
                } else {
                    content.title = "\(item.slot.rawValue) Prayer"
                    content.subtitle = item.slot.arabicName
                    content.body = "It is time for \(item.slot.rawValue) (\(prayerManager.formattedTime(item.time)))."
                }

                switch slotMode {
                case .silent:
                    continue
                case .banner:
                    content.sound = .default
                case .athan:
                    content.sound = UNNotificationSound(named: UNNotificationSoundName(activeCafFile))
                }

                let triggerComponents = calendar.dateComponents(
                    [.year, .month, .day, .hour, .minute, .second],
                    from: item.time
                )
                let trigger = UNCalendarNotificationTrigger(dateMatching: triggerComponents, repeats: false)
                let identifier = "\(notificationPrefix)\(dayString).\(item.slot.rawValue.lowercased())"
                let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)

                try? await center.add(request)
            }
        }
    }
}

extension NotificationManager: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.currentlyPreviewingReciter = nil
        }
    }
}
