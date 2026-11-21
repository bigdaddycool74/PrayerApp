import SwiftUI

enum AppTab: Hashable {
    case prayer
    case qibla
    case settings
}

struct ContentView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var notificationManager: NotificationManager
    @State private var selectedTab: AppTab = .prayer

    var body: some View {
        TabView(selection: $selectedTab) {
            PrayerView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Prayer", systemImage: "moon.stars.fill")
                }
                .tag(AppTab.prayer)

            QiblaView()
                .tabItem {
                    Label("Qibla", systemImage: "safari.fill")
                }
                .tag(AppTab.qibla)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(AppTab.settings)
        }
        .tint(themeManager.accentColor)
        .preferredColorScheme(themeManager.appearanceMode.colorScheme)
    }
}

#if DEBUG
#Preview {
    ContentView()
        .environmentObject(LocationManager())
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
        .environmentObject(NotificationManager())
}
#endif
