import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var selectedTab: Tab = .prayer

    enum Tab: Hashable {
        case prayer
        case qibla
        case settings
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            PrayerView()
                .tabItem {
                    Label("Prayer", systemImage: "moon.stars.fill")
                }
                .tag(Tab.prayer)

            QiblaView()
                .tabItem {
                    Label("Qibla", systemImage: "safari.fill")
                }
                .tag(Tab.qibla)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(Tab.settings)
        }
        .tint(themeManager.accentColor)
        .preferredColorScheme(themeManager.appearanceMode.colorScheme)
    }
}

#Preview {
    ContentView()
        .environmentObject(LocationManager())
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
}
