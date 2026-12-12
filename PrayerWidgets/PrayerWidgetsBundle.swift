import WidgetKit
import SwiftUI

struct PrayerTimesWidget: Widget {
    let kind: String = "PrayerTimesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerWidgetProvider()) { entry in
            PrayerWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Prayer Times")
        .description("View today's prayer schedule, Hijri date, and live countdown.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
        .contentMarginsDisabled()
    }
}

struct PrayerCheckInSmallWidget: Widget {
    let kind: String = "PrayerCheckInSmallWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerWidgetProvider()) { entry in
            InteractiveSmallPrayerCheckInView(entry: entry)
        }
        .configurationDisplayName("Prayer Check-In — Small")
        .description("Tap any of the 5 daily prayers to log completion directly from your Home Screen.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

struct PrayerCheckInMediumWidget: Widget {
    let kind: String = "PrayerCheckInMediumWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerWidgetProvider()) { entry in
            InteractiveMediumPrayerCheckInView(entry: entry)
        }
        .configurationDisplayName("Prayer Check-In — Schedule")
        .description("Live prayer countdown paired with interactive 5-prayer completion check-in.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

@main
struct PrayerWidgetsBundle: WidgetBundle {
    var body: some Widget {
        PrayerTimesWidget()
        PrayerCheckInSmallWidget()
        PrayerCheckInMediumWidget()
        #if canImport(ActivityKit)
        PrayerLiveActivity()
        #endif
    }
}
