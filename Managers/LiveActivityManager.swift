import Foundation
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Manages the lifecycle of PrayerApp's Dynamic Island & Lock Screen Live Activity (`ActivityKit`),
/// respecting user-configured pre-prayer (`leadMinutes`) and post-prayer (`postMinutes`) windows.
@MainActor
final class LiveActivityManager: ObservableObject {
    // MARK: - Published Settings

    @Published var isLiveActivityEnabled: Bool {
        didSet {
            guard isInitialized else { return }
            SharedPrayerStore.update({ $0.isLiveActivityEnabled = self.isLiveActivityEnabled }, reloadWidgets: false)
            if !isLiveActivityEnabled {
                statusMessage = nil
                Task {
                    await endAllActivities()
                }
            }
        }
    }

    /// Minutes before prayer time to show the Live Activity (5...60, step 5, default 30).
    @Published var leadMinutes: Int {
        didSet {
            let clamped = max(5, min(60, leadMinutes))
            if leadMinutes != clamped {
                leadMinutes = clamped
                return
            }
            guard isInitialized else { return }
            SharedPrayerStore.update({ $0.liveActivityLeadMinutes = self.leadMinutes }, reloadWidgets: false)
        }
    }

    /// Minutes after prayer time to keep the Live Activity visible before dismissing (0...30, step 5, default 10).
    @Published var postMinutes: Int {
        didSet {
            let clamped = max(0, min(30, postMinutes))
            if postMinutes != clamped {
                postMinutes = clamped
                return
            }
            guard isInitialized else { return }
            SharedPrayerStore.update({ $0.liveActivityPostMinutes = self.postMinutes }, reloadWidgets: false)
        }
    }

    @Published private(set) var statusMessage: String? = nil
    @Published private(set) var hasActiveActivity: Bool = false

    private var isInitialized = false

    // MARK: - Initialization

    init() {
        let saved = SharedPrayerStore.load()
        self.isLiveActivityEnabled = saved.isLiveActivityEnabled
        self.leadMinutes = max(5, min(60, saved.liveActivityLeadMinutes))
        self.postMinutes = max(0, min(30, saved.liveActivityPostMinutes))
        self.isInitialized = true
        refreshActiveState()
    }

    // MARK: - Lifecycle Sync

    func refreshActiveState() {
        #if canImport(ActivityKit)
        hasActiveActivity = !Activity<PrayerActivityAttributes>.activities.isEmpty
        #else
        hasActiveActivity = false
        #endif
    }

    func sync(prayerManager: PrayerManager, locationManager: LocationManager) {
        #if canImport(ActivityKit)
        Task {
            await syncAsync(prayerManager: prayerManager, locationManager: locationManager)
        }
        #endif
    }

    func startPreview(prayerManager: PrayerManager, locationManager: LocationManager) {
        #if canImport(ActivityKit)
        Task {
            await startPreviewAsync(prayerManager: prayerManager, locationManager: locationManager)
        }
        #endif
    }

    func stopPreview() {
        #if canImport(ActivityKit)
        Task {
            await endAllActivities()
            statusMessage = "Live Activity dismissed."
        }
        #endif
    }

    #if canImport(ActivityKit)
    private func syncAsync(prayerManager: PrayerManager, locationManager: LocationManager) async {
        let now = Date()

        // Always dismiss immediately if disabled
        guard isLiveActivityEnabled else {
            await endAllActivities()
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        // First clean up any expired activities (using the latest updated content state dismissAt)
        for activity in Activity<PrayerActivityAttributes>.activities {
            if now > activity.content.state.dismissAt {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }

        // Find if `now` falls inside any prayer's [prayerTime - leadMinutes, prayerTime + postMinutes] window
        let candidate = activeWindowCandidate(now: now, prayerManager: prayerManager)

        guard let target = candidate else {
            // Outside any scheduled prayer window — keep an active preview alive until its dismissAt, end others
            for activity in Activity<PrayerActivityAttributes>.activities where !activity.content.state.isPreview {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            refreshActiveState()
            return
        }

        let state = PrayerActivityAttributes.ContentState(
            prayerName: target.displayName,
            prayerTime: target.prayerTime,
            windowStart: target.windowStart,
            dismissAt: target.dismissAt,
            cityName: locationManager.cityName,
            isFastingHighlight: target.isFastingHighlight,
            systemIcon: target.systemIcon,
            isPreview: false
        )

        let content = ActivityContent(state: state, staleDate: target.dismissAt)

        // Reuse existing non-expired activity for the same prayerTime (avoiding duplicates)
        var matchedExisting = false
        for activity in Activity<PrayerActivityAttributes>.activities {
            let isExpired = now > activity.content.state.dismissAt
            let samePrayer = !isExpired
                && abs(activity.attributes.prayerTime.timeIntervalSince(target.prayerTime)) < 60
                && !activity.content.state.isPreview
            if samePrayer && !matchedExisting {
                matchedExisting = true
                await activity.update(content)
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }

        if !matchedExisting {
            let attributes = PrayerActivityAttributes(
                prayerName: target.displayName,
                prayerTime: target.prayerTime,
                windowStart: target.windowStart,
                dismissAt: target.dismissAt,
                cityName: locationManager.cityName,
                isFastingHighlight: target.isFastingHighlight
            )
            _ = try? Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        }
        refreshActiveState()
    }

    private func startPreviewAsync(prayerManager: PrayerManager, locationManager: LocationManager) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            statusMessage = "Live Activities are disabled in iOS Settings for Prayer Qibla."
            return
        }

        if !isLiveActivityEnabled {
            isLiveActivityEnabled = true
        }

        // Replace any currently running activities so there are no duplicates
        await endAllActivities()

        let now = Date()
        let nextSlot = prayerManager.nextUpcomingPrayer
        let normalizedNext = prayerManager.normalizedToMinute(prayerManager.nextPrayerTimestamp)
        let nextTime = normalizedNext > now
            ? normalizedNext
            : prayerManager.normalizedToMinute(now.addingTimeInterval(25 * 60))

        let isFasting = prayerManager.isFastingDay(nextTime)
        let (label, fastingHighlight) = resolvedLabel(
            for: nextSlot,
            prayerTime: nextTime,
            isFasting: isFasting,
            prayerManager: prayerManager
        )

        let windowStart = min(now.addingTimeInterval(-5 * 60), nextTime.addingTimeInterval(-Double(leadMinutes * 60)))
        let dismissAt = max(
            nextTime.addingTimeInterval(Double(postMinutes * 60)),
            now.addingTimeInterval(15 * 60)
        )

        let attributes = PrayerActivityAttributes(
            prayerName: label,
            prayerTime: nextTime,
            windowStart: windowStart,
            dismissAt: dismissAt,
            cityName: locationManager.cityName,
            isFastingHighlight: fastingHighlight
        )

        let state = PrayerActivityAttributes.ContentState(
            prayerName: label,
            prayerTime: nextTime,
            windowStart: windowStart,
            dismissAt: dismissAt,
            cityName: locationManager.cityName,
            isFastingHighlight: fastingHighlight,
            systemIcon: iconName(for: nextSlot, isFastingHighlight: fastingHighlight),
            isPreview: true
        )

        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: dismissAt),
                pushType: nil
            )
            refreshActiveState()
            statusMessage = "Live Activity started for \(label) — lock your iPhone to preview."
        } catch {
            refreshActiveState()
            statusMessage = "Could not start Live Activity: \(error.localizedDescription)"
        }
    }

    func endAllActivities() async {
        for activity in Activity<PrayerActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        refreshActiveState()
    }

    // MARK: - Candidate Window Resolution

    private struct WindowCandidate {
        let displayName: String
        let prayerTime: Date
        let windowStart: Date
        let dismissAt: Date
        let isFastingHighlight: Bool
        let systemIcon: String
    }

    private func activeWindowCandidate(now: Date, prayerManager: PrayerManager) -> WindowCandidate? {
        let leadSec = Double(leadMinutes * 60)
        let postSec = Double(postMinutes * 60)

        var items: [(PrayerSlot, Date)] = []

        // Include yesterday's Isha so a post-prayer window crossing midnight isn't cut off early.
        if let yesterday = prayerManager.gregorianCalendar.date(byAdding: .day, value: -1, to: now),
           let yesterdayIsha = prayerManager.scheduleItems(for: yesterday).first(where: { $0.slot == .isha }) {
            items.append((.isha, yesterdayIsha.time))
        }

        items.append(contentsOf:
            prayerManager.scheduleItems(for: now)
                .filter { $0.slot.isObligatoryPrayer }
                .map { ($0.slot, $0.time) }
        )

        if let tomorrow = prayerManager.gregorianCalendar.date(byAdding: .day, value: 1, to: now) {
            if let tomorrowFajr = prayerManager.scheduleItems(for: tomorrow).first(where: { $0.slot == .fajr }) {
                items.append((.fajr, tomorrowFajr.time))
            }
        }

        for (slot, time) in items {
            let start = time.addingTimeInterval(-leadSec)
            let end = time.addingTimeInterval(postSec)
            if now >= start && now <= end {
                let isFasting = prayerManager.isFastingDay(time)
                let (label, fastingHighlight) = resolvedLabel(
                    for: slot,
                    prayerTime: time,
                    isFasting: isFasting,
                    prayerManager: prayerManager
                )
                return WindowCandidate(
                    displayName: label,
                    prayerTime: time,
                    windowStart: start,
                    dismissAt: end,
                    isFastingHighlight: fastingHighlight,
                    systemIcon: iconName(for: slot, isFastingHighlight: fastingHighlight)
                )
            }
        }
        return nil
    }

    private func resolvedLabel(
        for slot: PrayerSlot,
        prayerTime: Date,
        isFasting: Bool,
        prayerManager: PrayerManager
    ) -> (String, Bool) {
        if isFasting && slot == .fajr {
            return ("Suhoor Ends (Fajr)", true)
        }
        if isFasting && slot == .maghrib {
            return ("Iftar (Maghrib)", true)
        }
        return (prayerManager.displayName(for: slot, on: prayerTime), false)
    }

    private func iconName(for slot: PrayerSlot, isFastingHighlight: Bool) -> String {
        if isFastingHighlight {
            return "moon.stars.fill"
        }
        switch slot {
        case .fajr: return "sunrise.fill"
        case .sunrise: return "sun.horizon.fill"
        case .dhuhr: return "sun.max.fill"
        case .asr: return "sun.min.fill"
        case .maghrib: return "sunset.fill"
        case .isha: return "moon.stars.fill"
        }
    }
    #endif
}
