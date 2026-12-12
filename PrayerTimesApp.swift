import SwiftUI

@main
struct PrayerTimesApp: App {
    @StateObject private var locationManager = LocationManager()
    @StateObject private var prayerManager = PrayerManager()
    @StateObject private var themeManager = ThemeManager()
    @StateObject private var notificationManager = NotificationManager()
    @StateObject private var quranManager = QuranManager()
    @StateObject private var quranAudioManager = QuranAudioManager()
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
                .preferredColorScheme(themeManager.appearanceMode.colorScheme)
                .onAppear {
                    locationManager.onLocationChanged = { newCoord in
                        prayerManager.updateCoordinates(
                            latitude: newCoord.latitude,
                            longitude: newCoord.longitude
                        )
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
                }
                .onChange(of: locationManager.coordinates.latitude) { _, newLat in
                    prayerManager.updateCoordinates(
                        latitude: newLat,
                        longitude: locationManager.coordinates.longitude
                    )
                    Task {
                        await notificationManager.rescheduleNotifications()
                    }
                }
                .onChange(of: locationManager.coordinates.longitude) { _, newLon in
                    prayerManager.updateCoordinates(
                        latitude: locationManager.coordinates.latitude,
                        longitude: newLon
                    )
                    Task {
                        await notificationManager.rescheduleNotifications()
                    }
                }
                .onChange(of: scenePhase) { _, newPhase in
                    quranAudioManager.handleScenePhaseChanged(isBackground: newPhase == .background)
                }
        }
    }
}
