import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Shared ActivityKit attributes for PrayerApp's Dynamic Island & Lock Screen Live Activity.
struct PrayerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let prayerName: String
        let prayerTime: Date
        let windowStart: Date
        let dismissAt: Date
        let cityName: String
        let isFastingHighlight: Bool
        let systemIcon: String
        let isPreview: Bool
    }

    let prayerName: String
    let prayerTime: Date
    let windowStart: Date
    let dismissAt: Date
    let cityName: String
    let isFastingHighlight: Bool
}
#endif
