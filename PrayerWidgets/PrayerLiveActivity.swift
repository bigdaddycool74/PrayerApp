import SwiftUI
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit

struct PrayerLiveActivity: Widget {
    private let oledCard = Color(red: 0.078, green: 0.086, blue: 0.102)   // #14161A
    private let warmGold = Color(red: 0.831, green: 0.686, blue: 0.216)   // #D4AF37
    private let skyBlue = Color(red: 0.220, green: 0.741, blue: 0.973)    // #38BDF8
    private let emerald = Color(red: 0.063, green: 0.725, blue: 0.506)    // #10B981

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerActivityAttributes.self) { context in
            let accent = context.state.isFastingHighlight ? warmGold : skyBlue
            let intervalStart = min(context.state.windowStart, context.state.prayerTime.addingTimeInterval(-60))
            let intervalEnd = context.state.prayerTime

            // MARK: - Lock Screen / StandBy Banner
            VStack(spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: 36, height: 36)
                        Image(systemName: context.state.systemIcon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(accent)
                    }

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text(context.state.prayerName)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            if context.state.isPreview {
                                Text("PREVIEW")
                                    .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(accent, in: Capsule())
                            }
                        }

                        HStack(spacing: 4) {
                            Image(systemName: "location.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(accent.opacity(0.9))
                            Text(context.state.cityName)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.64))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 6)

                    VStack(alignment: .trailing, spacing: 1) {
                        Text(SharedPrayerCalculator.formattedTime(context.state.prayerTime))
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        if Date() < context.state.prayerTime {
                            Text(context.attributes.prayerTime, style: .timer)
                                .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(accent)
                                .multilineTextAlignment(.trailing)
                                .lineLimit(1)
                        } else {
                            Text("Prayer Time")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(emerald)
                                .lineLimit(1)
                        }
                    }
                }

                // Sleek Horizon Progress Bar
                ProgressView(
                    timerInterval: intervalStart...intervalEnd,
                    countsDown: false,
                    label: { EmptyView() },
                    currentValueLabel: { EmptyView() }
                )
                .progressViewStyle(.linear)
                .tint(accent)
                .scaleEffect(x: 1, y: 1.15, anchor: .center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .activityBackgroundTint(oledCard)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let accent = context.state.isFastingHighlight ? warmGold : skyBlue
            let intervalStart = min(context.state.windowStart, context.state.prayerTime.addingTimeInterval(-60))
            let intervalEnd = context.state.prayerTime
            let now = Date()

            return DynamicIsland {
                // MARK: - Dynamic Island Expanded
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 7) {
                        Image(systemName: context.state.systemIcon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(accent)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(context.state.prayerName)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)

                            Text(context.state.cityName)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(SharedPrayerCalculator.formattedTime(context.state.prayerTime))
                            .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(context.state.isFastingHighlight ? "Fasting" : "Upcoming")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent)
                            .lineLimit(1)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 7) {
                        HStack {
                            Text(now < intervalEnd ? "Time Remaining" : "Prayer Time Arrived")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.65))

                            Spacer()

                            if now < intervalEnd {
                                Text(context.attributes.prayerTime, style: .timer)
                                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(accent)
                                    .multilineTextAlignment(.trailing)
                                    .lineLimit(1)
                            } else {
                                Text("Now")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(emerald)
                            }
                        }

                        ProgressView(
                            timerInterval: intervalStart...intervalEnd,
                            countsDown: false,
                            label: { EmptyView() },
                            currentValueLabel: { EmptyView() }
                        )
                        .progressViewStyle(.linear)
                        .tint(accent)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
            } compactLeading: {
                // MARK: - Dynamic Island Compact Leading
                HStack(spacing: 4) {
                    Image(systemName: context.state.systemIcon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(accent)

                    Text(Self.compactLabel(for: context.state.prayerName))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.leading, 2)
            } compactTrailing: {
                // MARK: - Dynamic Island Compact Trailing
                if now < intervalEnd {
                    Text(timerInterval: now...intervalEnd, countsDown: true)
                        .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accent)
                        .frame(maxWidth: 54, alignment: .trailing)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else {
                    Text("Now")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(emerald)
                        .padding(.trailing, 2)
                }
            } minimal: {
                // MARK: - Dynamic Island Minimal
                ProgressView(
                    timerInterval: intervalStart...intervalEnd,
                    countsDown: false,
                    label: { EmptyView() },
                    currentValueLabel: {
                        Image(systemName: context.state.systemIcon)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                )
                .progressViewStyle(.circular)
                .tint(accent)
            }
            .keylineTint(accent)
        }
    }

    private static func compactLabel(for prayerName: String) -> String {
        if prayerName.localizedCaseInsensitiveContains("Iftar") {
            return "Iftar"
        }
        if prayerName.localizedCaseInsensitiveContains("Suhoor") {
            return "Suhoor"
        }
        return prayerName
    }
}
#endif
