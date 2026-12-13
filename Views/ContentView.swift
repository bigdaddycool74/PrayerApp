import SwiftUI

enum AppTab: Hashable {
    case prayer
    case qibla
    case quran
    case adhkar
    case settings
}

struct ContentView: View {
    @EnvironmentObject private var themeManager: ThemeManager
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

            QuranView()
                .tabItem {
                    Label("Quran", systemImage: "book.fill")
                }
                .tag(AppTab.quran)

            AdhkarView()
                .tabItem {
                    Label("Adhkar", systemImage: "hands.sparkles")
                }
                .tag(AppTab.adhkar)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(AppTab.settings)
        }
        .tint(themeManager.accentColor)
    }
}

#if DEBUG
#Preview {
    ContentView()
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
