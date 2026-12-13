import SwiftUI

@main
struct PrayerTimesApp: App {
    @StateObject private var locationManager = LocationManager()
    @StateObject private var prayerManager = PrayerManager()
    @StateObject private var themeManager = ThemeManager()
    @StateObject private var notificationManager = NotificationManager()
    @StateObject private var quranManager = QuranManager()
    @StateObject private var quranAudioManager = QuranAudioManager()
    @StateObject private var liveActivityManager = LiveActivityManager()
    @StateObject private var ramadanFastStore = RamadanFastStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(locationManager)
                .environmentObject(prayerManager)
                .environmentObject(themeManager)
                .environmentObject(notificationManager)
                .environmentObject(quranManager)
                .environmentObject(quranAudioManager)
                .environmentObject(liveActivityManager)
                .environmentObject(ramadanFastStore)
                .preferredColorScheme(themeManager.appearanceMode.colorScheme)
                .onAppear {
                    locationManager.onLocationChanged = { newCoord in
                        prayerManager.updateCoordinates(
                            latitude: newCoord.latitude,
                            longitude: newCoord.longitude
                        )
                        liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                        Task {
                            await notificationManager.rescheduleNotifications()
                        }
                    }
                    locationManager.requestAccess()
                    prayerManager.updateCoordinates(
                        latitude: locationManager.coordinates.latitude,
                        longitude: locationManager.coordinates.longitude
                    )
                    notificationManager.bind(to: prayerManager)
                    liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                }
                .onChange(of: locationManager.coordinates.latitude) { _, newLat in
                    prayerManager.updateCoordinates(
                        latitude: newLat,
                        longitude: locationManager.coordinates.longitude
                    )
                    liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                    Task {
                        await notificationManager.rescheduleNotifications()
                    }
                }
                .onChange(of: locationManager.coordinates.longitude) { _, newLon in
                    prayerManager.updateCoordinates(
                        latitude: locationManager.coordinates.latitude,
                        longitude: newLon
                    )
                    liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                    Task {
                        await notificationManager.rescheduleNotifications()
                    }
                }
                .onChange(of: prayerManager.nextPrayerTimestamp) { _, _ in
                    liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                }
                .onChange(of: prayerManager.completedLog) { _, _ in
                    liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                }
                .onChange(of: liveActivityManager.isLiveActivityEnabled) { _, _ in
                    liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                }
                .onChange(of: liveActivityManager.leadMinutes) { _, _ in
                    liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                }
                .onChange(of: liveActivityManager.postMinutes) { _, _ in
                    liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    quranAudioManager.handleScenePhaseChanged(isBackground: newPhase == .background)
                    if newPhase == .active {
                        liveActivityManager.sync(prayerManager: prayerManager, locationManager: locationManager)
                    }
                }
        }
    }
}
