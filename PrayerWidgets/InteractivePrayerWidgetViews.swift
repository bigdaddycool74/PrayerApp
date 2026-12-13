import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Interactive Small Widget (Prayer Check-In — Small)

struct InteractiveSmallPrayerCheckInView: View {
    let entry: PrayerWidgetEntry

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

    private var obligatoryRows: [WidgetPrayerRow] {
        entry.rows.filter { $0.slot.isObligatory }
    }

    private var loggedCount: Int {
        obligatoryRows.filter { $0.time <= entry.date && entry.completedToday.contains($0.slot.rawValue) }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top Header: Hijri Date + X/5 Logged Pill
            HStack(spacing: 4) {
                Text(entry.hijriDateText)
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(primaryText.opacity(0.90))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Spacer(minLength: 2)

                Text("\(loggedCount)/5 Logged")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(loggedCount == 5 ? .black : accent)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(loggedCount == 5 ? accent : accent.opacity(isDark ? 0.18 : 0.14))
                    )
                    .lineLimit(1)
                    .layoutPriority(1)
            }

            Rectangle()
                .fill(subtleBorder)
                .frame(height: 0.5)
                .padding(.vertical, 5)

            // 5 Obligatory Interactive Prayer Rows
            VStack(spacing: 2.5) {
                ForEach(obligatoryRows) { row in
                    let isFuture = row.time > entry.date
                    let isDone = !isFuture && entry.completedToday.contains(row.slot.rawValue)
                    let isCurrent = row.isCurrent

                    Button(intent: TogglePrayerCompletionIntent(prayer: row.slot)) {
                        HStack(spacing: 4.5) {
                            ZStack {
                                Circle()
                                    .stroke(
                                        isDone ? accent : secondaryText.opacity(isFuture ? 0.30 : 0.45),
                                        lineWidth: 1.4
                                    )
                                    .frame(width: 14, height: 14)

                                if isDone {
                                    Circle()
                                        .fill(accent)
                                        .frame(width: 14, height: 14)

                                    Image(systemName: "checkmark")
                                        .font(.system(size: 7.5, weight: .black))
                                        .foregroundStyle(.black)
                                }
                            }

                            Text(row.slot.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))
                                .font(.system(size: 11, weight: isCurrent ? .bold : .semibold, design: .rounded))
                                .foregroundStyle(
                                    isCurrent ? primaryText :
                                    isDone ? secondaryText : primaryText.opacity(0.90)
                                )
                                .strikethrough(isDone && !isCurrent, color: secondaryText.opacity(0.5))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .layoutPriority(2)

                            if isCurrent {
                                Text("NOW")
                                    .font(.system(size: 6.5, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 3.5)
                                    .padding(.vertical, 1)
                                    .background(accent, in: Capsule())
                                    .fixedSize()
                            }

                            Spacer(minLength: 2)

                            Text(SharedPrayerCalculator.formattedTime(row.time, includePeriod: false))
                                .font(.system(size: 10.5, weight: isCurrent ? .bold : .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(isCurrent ? accent : secondaryText)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isCurrent ? accent.opacity(isDark ? 0.16 : 0.13) : .clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(isCurrent ? accent.opacity(0.42) : .clear, lineWidth: 0.7)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isFuture)
                    .opacity(isFuture ? 0.45 : 1.0)
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .containerBackground(for: .widget) {
            ZStack {
                surfaceBase
                RadialGradient(
                    colors: [accent.opacity(isDark ? 0.18 : 0.12), .clear],
                    center: .topTrailing,
                    startRadius: 8,
                    endRadius: 170
                )
            }
        }
    }
}

// MARK: - Interactive Medium Widget (Prayer Check-In — Schedule)

struct InteractiveMediumPrayerCheckInView: View {
    let entry: PrayerWidgetEntry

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

    private var obligatoryRows: [WidgetPrayerRow] {
        entry.rows.filter { $0.slot.isObligatory }
    }

    private var loggedCount: Int {
        obligatoryRows.filter { $0.time <= entry.date && entry.completedToday.contains($0.slot.rawValue) }.count
    }

    private var windowProgress: Double {
        let start = min(entry.currentWindowStart, entry.nextPrayerTime.addingTimeInterval(-1))
        let total = max(1.0, entry.nextPrayerTime.timeIntervalSince(start))
        let elapsed = max(0.0, entry.date.timeIntervalSince(start))
        return min(1.0, max(0.0, elapsed / total))
    }

    var body: some View {
        HStack(spacing: 10) {
            // LEFT COLUMN: Compact Summary (City, Current Prayer, Mini Solar Arc & Countdown)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3.5) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(accent)
                    Text(entry.cityName)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 2)

                Text(entry.currentPrayer.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                WidgetSolarHorizonArc(
                    slot: entry.currentPrayer,
                    progress: windowProgress,
                    accent: accent,
                    isDark: isDark
                )
                .frame(height: 22)
                .padding(.vertical, 2)

                Spacer(minLength: 2)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 3) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(accent)
                        Text("Next: \(entry.nextPrayer.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }

                    HStack(spacing: 3) {
                        if entry.nextPrayerTime > entry.date {
                            Text(timerInterval: entry.date...entry.nextPrayerTime, countsDown: true)
                                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        Text("· \(SharedPrayerCalculator.formattedTime(entry.nextPrayerTime, includePeriod: false))")
                            .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(secondaryText)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
            }
            .frame(minWidth: 106, maxWidth: 106, maxHeight: .infinity, alignment: .leading)

            Rectangle()
                .fill(subtleBorder)
                .frame(width: 0.75)
                .padding(.vertical, 4)

            // RIGHT COLUMN: X/5 Logged Header + Spacious 5 Interactive Prayer Check-In Rows
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Today")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(secondaryText)

                    Spacer(minLength: 4)

                    Text("\(loggedCount)/5 Logged")
                        .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(loggedCount == 5 ? .black : accent)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(loggedCount == 5 ? accent : accent.opacity(isDark ? 0.18 : 0.14))
                        )
                        .lineLimit(1)
                        .fixedSize()
                }

                VStack(spacing: 2.5) {
                    ForEach(obligatoryRows) { row in
                        let isFuture = row.time > entry.date
                        let isDone = !isFuture && entry.completedToday.contains(row.slot.rawValue)
                        let isCurrent = row.isCurrent

                        Button(intent: TogglePrayerCompletionIntent(prayer: row.slot)) {
                            HStack(spacing: 7) {
                                ZStack {
                                    Circle()
                                        .stroke(
                                            isDone ? accent : secondaryText.opacity(isFuture ? 0.30 : 0.45),
                                            lineWidth: 1.5
                                        )
                                        .frame(width: 16, height: 16)

                                    if isDone {
                                        Circle()
                                            .fill(accent)
                                            .frame(width: 16, height: 16)

                                        Image(systemName: "checkmark")
                                            .font(.system(size: 8.5, weight: .black))
                                            .foregroundStyle(.black)
                                    }
                                }

                                Text(row.slot.displayName(on: entry.date, useJumuah: entry.showJumuahOnFridays))
                                    .font(.system(size: 12, weight: isCurrent ? .bold : .semibold, design: .rounded))
                                    .foregroundStyle(
                                        isCurrent ? primaryText :
                                        isDone ? secondaryText : primaryText.opacity(0.92)
                                    )
                                    .strikethrough(isDone && !isCurrent, color: secondaryText.opacity(0.5))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.9)
                                    .layoutPriority(2)

                                if isCurrent {
                                    Text("NOW")
                                        .font(.system(size: 7, weight: .heavy, design: .rounded))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 4.5)
                                        .padding(.vertical, 1.5)
                                        .background(accent, in: Capsule())
                                        .fixedSize()
                                }

                                Spacer(minLength: 6)

                                Text(SharedPrayerCalculator.formattedTime(row.time, includePeriod: false))
                                    .font(.system(size: 11.5, weight: isCurrent ? .bold : .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(isCurrent ? accent : secondaryText)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                    .fill(isCurrent ? accent.opacity(isDark ? 0.16 : 0.13) : .clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                    .stroke(isCurrent ? accent.opacity(0.40) : .clear, lineWidth: 0.7)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isFuture)
                        .opacity(isFuture ? 0.45 : 1.0)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .containerBackground(for: .widget) {
            ZStack {
                surfaceBase
                RadialGradient(
                    colors: [accent.opacity(isDark ? 0.18 : 0.12), .clear],
                    center: .topLeading,
                    startRadius: 8,
                    endRadius: 240
                )
            }
        }
    }
}

// MARK: - Compact Solar Horizon Arc for Medium Interactive Widget

private struct WidgetSolarHorizonArc: View {
    let slot: WidgetPrayerSlot
    let progress: Double
    let accent: Color
    let isDark: Bool

    private var slotIndex: Int {
        switch slot {
        case .fajr: return 0
        case .sunrise: return 1
        case .dhuhr: return 2
        case .asr: return 3
        case .maghrib: return 4
        case .isha: return 5
        }
    }

    private var orbColor: Color {
        switch slot {
        case .fajr, .isha: return Color(red: 0.80, green: 0.85, blue: 1.0)
        case .sunrise: return Color(red: 1.0, green: 0.78, blue: 0.38)
        case .dhuhr: return Color(red: 1.0, green: 0.92, blue: 0.70)
        case .asr: return Color(red: 1.0, green: 0.84, blue: 0.52)
        case .maghrib: return Color(red: 1.0, green: 0.62, blue: 0.34)
        }
    }

    private func arcPoint(t: Double, size: CGSize) -> CGPoint {
        let edge: CGFloat = 5
        let rise: CGFloat = max(12, size.height - 10)
        let baseY: CGFloat = size.height - 4
        let x = edge + (size.width - edge * 2) * CGFloat(t)
        let y = baseY - rise * CGFloat(4 * t * (1 - t))
        return CGPoint(x: x, y: y)
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let startT = 0.04 + 0.92 * Double(slotIndex) / 5.0
            let endT = slotIndex < 5 ? (0.04 + 0.92 * Double(slotIndex + 1) / 5.0) : 1.0
            let orbT = min(1.0, max(0.0, startT + (endT - startT) * progress))
            let orbPos = arcPoint(t: orbT, size: size)

            ZStack {
                // Full dashed horizon track
                Path { path in
                    for k in 0...32 {
                        let pt = arcPoint(t: Double(k) / 32.0, size: size)
                        if k == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                }
                .stroke(
                    (isDark ? Color.white : Color.black).opacity(0.18),
                    style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [2.5, 3])
                )

                // Elapsed illuminated arc
                Path { path in
                    let steps = max(2, Int(32 * orbT))
                    for k in 0...steps {
                        let pt = arcPoint(t: orbT * Double(k) / Double(steps), size: size)
                        if k == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                }
                .stroke(
                    LinearGradient(
                        colors: [accent.opacity(0.35), accent],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                )

                // Soft glowing solar/lunar orb
                Circle()
                    .fill(orbColor.opacity(0.35))
                    .frame(width: 14, height: 14)
                    .position(orbPos)

                Circle()
                    .fill(orbColor)
                    .frame(width: 6.5, height: 6.5)
                    .shadow(color: orbColor.opacity(0.8), radius: 3)
                    .position(orbPos)
            }
        }
    }
}
