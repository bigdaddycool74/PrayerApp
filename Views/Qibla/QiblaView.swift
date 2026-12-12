import SwiftUI
import UIKit

struct QiblaView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    private let goldAccent = Color(red: 0.93, green: 0.78, blue: 0.42)

    private var activeHeading: Double {
        locationManager.headingDegrees
    }

    private var qiblaBearing: Double {
        locationManager.qiblaBearing
    }

    /// Precision lock window: within ±2° of the Kaaba bearing.
    private static let lockToleranceDegrees: Double = 2.0
    private static let hapticDebounce: TimeInterval = 1.2

    private var isAligned: Bool {
        abs(locationManager.angularDeltaToQibla) <= Self.lockToleranceDegrees
    }

    private let emerald = Color(red: 0.16, green: 0.78, blue: 0.50)

    /// Continuous (unwrapped) heading so the dial never spins the long way around at 0°/360°.
    @State private var displayHeading: Double = 0
    @State private var lastHapticDate: Date = .distantPast
    private let hapticGenerator = UIImpactFeedbackGenerator(style: .medium)

    private func unwrap(_ newHeading: Double) {
        var delta = (newHeading - displayHeading).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        displayHeading += delta
    }

    private func fireLockHaptic() {
        let now = Date()
        guard now.timeIntervalSince(lastHapticDate) >= Self.hapticDebounce else { return }
        lastHapticDate = now
        hapticGenerator.impactOccurred(intensity: 0.9)
    }

    var body: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        ZStack {
            bg.ignoresSafeArea()

            if isAligned {
                RadialGradient(
                    colors: [accent.opacity(0.22), .clear],
                    center: .center,
                    startRadius: 20,
                    endRadius: 320
                )
                .ignoresSafeArea()
                .transition(.opacity)
            }

            VStack(spacing: 28) {
                topStatusHeader(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)

                Spacer(minLength: 0)

                compassDial(bg: bg, card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)

                alignmentReadoutCard(card: card, primaryText: primaryText, secondaryText: secondaryText, border: border, accent: accent)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .onAppear {
            displayHeading = activeHeading
            hapticGenerator.prepare()
        }
        .onChange(of: activeHeading) { _, newValue in
            unwrap(newValue)
        }
        .onChange(of: isAligned) { _, aligned in
            if aligned { fireLockHaptic() } else { hapticGenerator.prepare() }
        }
        .animation(.easeInOut(duration: 0.35), value: isAligned)
    }

    // MARK: - Top Header

    private func topStatusHeader(card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: "location.north.line.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                Text(locationManager.cityName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(primaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(card, in: Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 1))

            Spacer()

            Text(String(format: "%.4f°, %.4f°", locationManager.coordinates.latitude, locationManager.coordinates.longitude))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(secondaryText)
        }
    }

    // MARK: - Compass Dial

    private func compassDial(bg: Color, card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
        ZStack {
            // Soft emerald-gold outer halo when locked on the Kaaba
            Circle()
                .stroke(
                    AngularGradient(
                        colors: [emerald, goldAccent, emerald, goldAccent, emerald],
                        center: .center
                    ),
                    lineWidth: 6
                )
                .frame(width: 304, height: 304)
                .blur(radius: 10)
                .opacity(isAligned ? 0.85 : 0)

            Circle()
                .stroke(
                    isAligned ? emerald.opacity(0.9) : border,
                    lineWidth: isAligned ? 3 : 1.5
                )
                .frame(width: 300, height: 300)
                .shadow(color: isAligned ? goldAccent.opacity(0.45) : .clear, radius: 18)

            Circle()
                .fill(card)
                .frame(width: 284, height: 284)

            VStack(spacing: 0) {
                Capsule()
                    .fill(isAligned ? accent : primaryText)
                    .frame(width: 4, height: 18)
                    .offset(y: -152)
                Spacer()
            }
            .frame(width: 300, height: 300)

            ZStack {
                // Rub el Hizb octagram + fine concentric degree rings
                rubElHizbLinework(color: primaryText)
                fineDegreeTicks(color: primaryText)

                ForEach(0..<60, id: \.self) { index in
                    let angle = Double(index) * 6.0
                    let isCardinal = index % 15 == 0
                    let isMajor = index % 5 == 0

                    Rectangle()
                        .fill(
                            index == 0 ? Color.red.opacity(0.85) :
                            isCardinal ? primaryText.opacity(0.8) :
                            isMajor ? primaryText.opacity(0.35) : primaryText.opacity(0.14)
                        )
                        .frame(
                            width: isCardinal ? 2.2 : 1,
                            height: isCardinal ? 14 : (isMajor ? 9 : 5)
                        )
                        .offset(y: -126)
                        .rotationEffect(.degrees(angle))
                }

                cardinalLabel("N", angle: 0, color: .red.opacity(0.9))
                cardinalLabel("E", angle: 90, color: primaryText.opacity(0.7))
                cardinalLabel("S", angle: 180, color: primaryText.opacity(0.7))
                cardinalLabel("W", angle: 270, color: primaryText.opacity(0.7))

                qiblaNeedle(accent: accent)
                    .rotationEffect(.degrees(qiblaBearing))
            }
            .rotationEffect(.degrees(-displayHeading))
            .animation(.interpolatingSpring(stiffness: 120, damping: 18), value: displayHeading)

            ZStack {
                Circle()
                    .fill(bg)
                    .frame(width: 68, height: 68)
                    .overlay(
                        Circle()
                            .stroke(isAligned ? accent : border, lineWidth: 1.5)
                    )

                VStack(spacing: 2) {
                    Image(systemName: isAligned ? "checkmark.seal.fill" : "cube.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isAligned ? accent : goldAccent)

                    Text("KAABA")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(secondaryText)
                }
            }
        }
    }

    /// Rub el Hizb: two overlapping squares (an eight-pointed star) with a ring and inner octagon.
    private func rubElHizbLinework(color: Color) -> some View {
        let radius: CGFloat = 96
        return ZStack {
            ForEach(0..<2, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .stroke(color.opacity(0.10), lineWidth: 0.8)
                    .frame(width: radius * 1.4142, height: radius * 1.4142)
                    .rotationEffect(.degrees(i == 0 ? 0 : 45))
            }
            Circle()
                .stroke(color.opacity(0.08), lineWidth: 0.8)
                .frame(width: radius * 2, height: radius * 2)
            Circle()
                .stroke(color.opacity(0.07), lineWidth: 0.8)
                .frame(width: radius * 1.08, height: radius * 1.08)
            Circle()
                .stroke(goldAccent.opacity(0.10), style: StrokeStyle(lineWidth: 0.8, dash: [1.5, 3]))
                .frame(width: radius * 1.5, height: radius * 1.5)
        }
    }

    /// Fine 2° ticks hugging the rim plus a concentric inner ring of 5° ticks with 30° numerals.
    private func fineDegreeTicks(color: Color) -> some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)

            func tick(deg: Double, inner: CGFloat, outer: CGFloat, width: CGFloat, opacity: Double) {
                let a = (deg - 90) * .pi / 180
                var path = Path()
                path.move(to: CGPoint(x: center.x + inner * CGFloat(cos(a)), y: center.y + inner * CGFloat(sin(a))))
                path.addLine(to: CGPoint(x: center.x + outer * CGFloat(cos(a)), y: center.y + outer * CGFloat(sin(a))))
                context.stroke(path, with: .color(color.opacity(opacity)), lineWidth: width)
            }

            // Outer rim: every 2° (skipping the 6° ticks drawn by the main ring)
            for i in 0..<180 where (i * 2) % 6 != 0 {
                tick(deg: Double(i * 2), inner: 136, outer: 140, width: 0.6, opacity: 0.16)
            }
            // Inner concentric ring: every 5°
            for i in 0..<72 {
                let major = i % 6 == 0
                tick(deg: Double(i * 5), inner: major ? 100 : 103, outer: 107, width: major ? 1.0 : 0.6, opacity: major ? 0.30 : 0.14)
            }
        }
        .frame(width: 284, height: 284)
        .allowsHitTesting(false)
    }

    private func cardinalLabel(_ title: String, angle: Double, color: Color) -> some View {
        VStack {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .padding(.top, 28)
            Spacer()
        }
        .frame(width: 284, height: 284)
        .rotationEffect(.degrees(angle))
    }

    private func qiblaNeedle(accent: Color) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(isAligned ? accent : goldAccent)
                    .frame(width: 26, height: 26)
                    .shadow(color: (isAligned ? accent : goldAccent).opacity(0.6), radius: 10)

                Image(systemName: "location.north.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.black)
            }
            .offset(y: -15)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [isAligned ? accent : goldAccent, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 3, height: 85)
                .offset(y: -10)

            Spacer()
        }
        .frame(width: 284, height: 284)
    }

    // MARK: - Readout Card

    private func alignmentReadoutCard(card: Color, primaryText: Color, secondaryText: Color, border: Color, accent: Color) -> some View {
        let cardinal = LocationManager.cardinalDirection(for: qiblaBearing)

        return VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(Int(qiblaBearing.rounded()))° \(cardinal)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(primaryText)

                Text("Qibla Bearing")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(secondaryText)
            }

            HStack(spacing: 8) {
                Circle()
                    .fill(isAligned ? accent : goldAccent)
                    .frame(width: 8, height: 8)

                Text(
                    isAligned
                    ? "Aligned with the Kaaba in Mecca"
                    : "Rotate device until the Qibla needle aligns with the top marker (Heading: \(Int(activeHeading.rounded()))°)"
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(isAligned ? accent : secondaryText)
                .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                (isAligned ? accent : primaryText).opacity(0.10),
                in: Capsule()
            )
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .background(card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(isAligned ? accent.opacity(0.45) : border, lineWidth: 1)
        )
    }
}

#if DEBUG
#Preview {
    QiblaView()
        .environmentObject(LocationManager())
        .environmentObject(ThemeManager())
}
#endif
