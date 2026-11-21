import SwiftUI

@main
struct PrayerTimesApp: App {
    @StateObject private var locationManager = LocationManager()
    @StateObject private var prayerManager = PrayerManager()
    @StateObject private var themeManager = ThemeManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(locationManager)
                .environmentObject(prayerManager)
                .environmentObject(themeManager)
                .preferredColorScheme(themeManager.appearanceMode.colorScheme)
                .onAppear {
                    locationManager.requestAccess()
                    prayerManager.updateCoordinates(
                        latitude: locationManager.coordinates.latitude,
                        longitude: locationManager.coordinates.longitude
                    )
                }
                .onChange(of: locationManager.coordinates.latitude) { _, newLat in
                    prayerManager.updateCoordinates(
                        latitude: newLat,
                        longitude: locationManager.coordinates.longitude
                    )
                }
                .onChange(of: locationManager.coordinates.longitude) { _, newLon in
                    prayerManager.updateCoordinates(
                        latitude: locationManager.coordinates.latitude,
                        longitude: newLon
                    )
                }
        }
    }
}
