import SwiftUI
import WidgetKit

struct PrayerWidgetEntryView: View {
    let entry: PrayerWidgetEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme

    private var isDark: Bool {
        SharedPrayerCalculator.resolveIsDark(
            appearanceRawValue: entry.appearanceModeRawValue,
            systemScheme: systemScheme
        )
    }

    private var accent: Color {
        SharedPrayerCalculator.themeAccentColor(rawValue: entry.accentThemeRawValue)
    }

    private var surfaceBase: Color {
        isDark
            ? Color(red: 0.055, green: 0.070, blue: 0.095)
            : Color(red: 0.96, green: 0.97, blue: 0.985)
    }

    private var primaryText: Color {
        isDark ? .white : Color(red: 0.07, green: 0.09, blue: 0.12)
    }

    private var secondaryText: Color {
        isDark ? .white.opacity(0.62) : Color(red: 0.35, green: 0.40, blue: 0.47)
    }

    private var subtleBorder: Color {
        isDark ? .white.opacity(0.09) : .black.opacity(0.08)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                AccessoryRectangularPrayerView(entry: entry)
            case .accessoryCircular:
                AccessoryCircularPrayerView(entry: entry)
            case .accessoryInline:
                AccessoryInlinePrayerView(entry: entry)
            case .systemMedium:
                MediumPrayerWidgetView(
                    entry: entry,
                    isDark: isDark,
                    accent: accent,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    subtleBorder: subtleBorder
                )
            default:
                SmallPrayerWidgetView(
                    entry: entry,
                    isDark: isDark,
                    accent: accent,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    subtleBorder: subtleBorder
                )
            }
        }
        .containerBackground(for: .widget) {
            if isAccessoryFamily {
                Color.clear
            } else {
                ZStack {
                    surfaceBase
                    RadialGradient(
                        colors: [accent.opacity(isDark ? 0.18 : 0.12), .clear],
                        center: .topTrailing,
                        startRadius: 8,
                        endRadius: family == .systemMedium ? 260 : 170
                    )
                }
            }
        }
    }

    private var isAccessoryFamily: Bool {
        switch family {
        case .accessoryRectangular, .accessoryCircular, .accessoryInline: return true
        default: return false
        }
    }
}

// MARK: - Lock Screen Accessories

/// Next prayer name, exact time, and a live native system countdown.
private struct AccessoryRectangularPrayerView: View {
    let entry: PrayerWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: entry.nextPrayer.systemIcon)
                    .font(.system(size: 12, weight: .semibold))
                    .widgetAccentable()
                Text(entry.nextPrayer.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .widgetAccentable()
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(SharedPrayerCalculator.formattedTime(entry.nextPrayerTime))
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            HStack(spacing: 4) {
                Text("in")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(entry.nextPrayerTime, style: .timer)
                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Text(entry.cityName)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Pillars-style circular Lock Screen widget: subtle progress ring with prayer icon, name, and time.
private struct AccessoryCircularPrayerView: View {
    let entry: PrayerWidgetEntry

    private var windowProgress: Double {
        let start = min(entry.currentWindowStart, entry.nextPrayerTime.addingTimeInterval(-1))
        let total = max(1.0, entry.nextPrayerTime.timeIntervalSince(start))
        let elapsed = max(0.0, entry.date.timeIntervalSince(start))
        return min(1.0, max(0.0, elapsed / total))
    }

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()

            Circle()
                .stroke(.primary.opacity(0.22), lineWidth: 3)
                .padding(1.5)

            Circle()
                .trim(from: 0, to: windowProgress)
                .stroke(.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(1.5)
                .widgetAccentable()

            VStack(spacing: 1) {
                Image(systemName: entry.nextPrayer.systemIcon)
                    .font(.system(size: 10, weight: .semibold))
                    .widgetAccentable()

                Text(entry.nextPrayer.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(SharedPrayerCalculator.formattedTime(entry.nextPrayerTime, includePeriod: false))
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 6)
        }
    }
}

/// `Asr • 3:45 PM`
private struct AccessoryInlinePrayerView: View {
    let entry: PrayerWidgetEntry

    var body: some View {
        Text("\(entry.nextPrayer.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays)) • \(SharedPrayerCalculator.formattedTime(entry.nextPrayerTime))")
    }
}

// MARK: - Small Square Widget (All 6 Prayer Times + Hijri Date + Live Countdown)

private struct SmallPrayerWidgetView: View {
    let entry: PrayerWidgetEntry
    let isDark: Bool
    let accent: Color
    let primaryText: Color
    let secondaryText: Color
    let subtleBorder: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top Hijri Date Header
            HStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(accent.opacity(isDark ? 0.22 : 0.16))
                        .frame(width: 16, height: 16)

                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(accent)
                }

                Text(entry.hijriDateText)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(primaryText.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(subtleBorder)
                .frame(height: 0.5)
                .padding(.vertical, 5)

            // 6 Prayer Times List (Fajr through Isha)
            VStack(spacing: 2.5) {
                ForEach(entry.rows) { row in
                    let isHighlighted = row.isNext || row.isCurrent
                    HStack(spacing: 4) {
                        HStack(spacing: 4) {
                            if row.isNext {
                                Circle()
                                    .fill(accent)
                                    .frame(width: 4, height: 4)
                            }
                            Text(row.slot.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))
                                .font(.system(size: 11, weight: isHighlighted ? .bold : .medium, design: .rounded))
                                .foregroundStyle(
                                    row.isNext ? accent :
                                    row.isCurrent ? primaryText : secondaryText
                                )
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        Text(SharedPrayerCalculator.formattedTime(row.time))
                            .font(.system(size: 11, weight: isHighlighted ? .bold : .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(
                                row.isNext ? accent :
                                row.isCurrent ? primaryText : primaryText.opacity(0.86)
                            )
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(row.isNext ? accent.opacity(isDark ? 0.14 : 0.12) : .clear)
                    )
                }
            }

            Spacer(minLength: 3)

            // Live Countdown Footer
            HStack(spacing: 4) {
                Text("\(entry.nextPrayer.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays)) in")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(secondaryText)
                    .lineLimit(1)
                    .layoutPriority(1)

                if entry.nextPrayerTime > entry.date {
                    Text(timerInterval: entry.date...entry.nextPrayerTime, countsDown: true)
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accent)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
    }
}

// MARK: - Medium Wide Widget (Hijri + Sunrise Header, 5-Column Prayer Strip, Live Countdown)

private struct MediumPrayerWidgetView: View {
    let entry: PrayerWidgetEntry
    let isDark: Bool
    let accent: Color
    let primaryText: Color
    let secondaryText: Color
    let subtleBorder: Color

    private let sunriseGold = Color(red: 0.96, green: 0.76, blue: 0.28)

    private var obligatoryRows: [WidgetPrayerRow] {
        entry.rows.filter { $0.slot.isObligatory }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Row: App Badge + Hijri Date & City (Left) | Sunrise Pill (Right)
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(isDark ? 0.30 : 0.22), accent.opacity(isDark ? 0.12 : 0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(accent.opacity(0.35), lineWidth: 0.8)
                            )
                            .frame(width: 32, height: 32)

                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accent)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(entry.hijriDay)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(primaryText)
                            Text(entry.hijriMonthYear)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(primaryText.opacity(0.82))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }

                        HStack(spacing: 3) {
                            Image(systemName: "location.fill")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(accent)
                            Text(entry.cityName)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(secondaryText)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                // Sunrise Badge
                HStack(spacing: 6) {
                    Image(systemName: "sun.horizon.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(sunriseGold)

                    VStack(alignment: .trailing, spacing: 0) {
                        Text("Sunrise")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(secondaryText)
                        Text(SharedPrayerCalculator.formattedTime(entry.sunriseTime))
                            .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(primaryText)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(primaryText.opacity(isDark ? 0.06 : 0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(subtleBorder, lineWidth: 0.8)
                )
            }

            Spacer(minLength: 8)

            // Middle Row: 5 Obligatory Prayers Strip (Pillars + QuranMajeed Style)
            HStack(spacing: 4) {
                ForEach(obligatoryRows) { row in
                    let isActive = row.isNext || row.isCurrent
                    let isAccentHighlight = row.isNext

                    VStack(spacing: 4) {
                        Text(row.slot.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))
                            .font(.system(size: 10, weight: isActive ? .bold : .medium, design: .rounded))
                            .foregroundStyle(
                                isAccentHighlight ? accent :
                                isActive ? primaryText : secondaryText
                            )
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Image(systemName: row.slot.systemIcon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(
                                isAccentHighlight ? accent :
                                isActive ? primaryText.opacity(0.9) : secondaryText.opacity(0.65)
                            )
                            .frame(height: 13)

                        Text(SharedPrayerCalculator.formattedTime(row.time, includePeriod: false))
                            .font(.system(size: 13, weight: isActive ? .bold : .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(
                                isAccentHighlight ? accent :
                                isActive ? primaryText : primaryText.opacity(0.88)
                            )
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        // Bottom Accent Underline Indicator (Pillars-inspired)
                        Capsule()
                            .fill(isAccentHighlight ? accent : (row.isCurrent ? primaryText.opacity(0.35) : .clear))
                            .frame(width: 22, height: 2.5)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                isAccentHighlight
                                    ? accent.opacity(isDark ? 0.14 : 0.12)
                                    : (row.isCurrent ? primaryText.opacity(isDark ? 0.05 : 0.04) : .clear)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(
                                isAccentHighlight ? accent.opacity(0.38) : .clear,
                                lineWidth: 0.8
                            )
                    )
                }
            }

            Spacer(minLength: 6)

            // Bottom Live Countdown Bar
            HStack(spacing: 5) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(accent)

                (
                    Text("Next: ")
                        .foregroundStyle(secondaryText) +
                    Text(entry.nextPrayer.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))
                        .fontWeight(.bold)
                        .foregroundStyle(primaryText) +
                    Text(" in")
                        .foregroundStyle(secondaryText)
                )
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .lineLimit(1)
                .layoutPriority(1)

                if entry.nextPrayerTime > entry.date {
                    Text(timerInterval: entry.date...entry.nextPrayerTime, countsDown: true)
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accent)
                        .multilineTextAlignment(.leading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 4)

                Text(SharedPrayerCalculator.formattedTime(entry.nextPrayerTime))
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(secondaryText)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
