import SwiftUI
import UIKit

struct QiblaView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    private let goldAccent = Color(red: 0.831, green: 0.686, blue: 0.216)  // #D4AF37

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

    private let emerald = Color(red: 0.063, green: 0.725, blue: 0.506)  // #10B981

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

            // Outer bezel ring: gold double-rule at rest, full emerald-gold light-up when aligned
            Circle()
                .stroke(
                    isAligned
                        ? AnyShapeStyle(AngularGradient(colors: [emerald, goldAccent, emerald, goldAccent, emerald], center: .center))
                        : AnyShapeStyle(bezelGold.opacity(0.35)),
                    lineWidth: isAligned ? 5 : 2
                )
                .frame(width: 300, height: 300)
                .shadow(color: isAligned ? emerald.opacity(0.55) : .clear, radius: 14)
            Circle()
                .stroke(bezelSilver.opacity(isAligned ? 0.0 : 0.28), lineWidth: 0.8)
                .frame(width: 294, height: 294)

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
                // Inner astrolabe: Rub el Hizb octagram + concentric gold / emerald-teal linework
                astrolabeLinework()

                // Outer bezel: crisp 0-360 degree ticks (gold + silver) with numerals every 30 degrees
                bezelTicks()
                ForEach(0..<12, id: \.self) { i in
                    bezelNumeral(degrees: i * 30)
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

    private var bezelGold: Color { Color(red: 0.831, green: 0.686, blue: 0.216) }   // #D4AF37
    private var bezelSilver: Color { Color(red: 0.78, green: 0.80, blue: 0.84) }
    private var tealEmerald: Color { Color(red: 0.063, green: 0.725, blue: 0.506) }  // #10B981

    /// Rub el Hizb octagram (two overlapping squares) with concentric circles and radial spokes.
    /// Gold #D4AF37 @ 22% and emerald-teal #10B981 @ 18%.
    private func astrolabeLinework() -> some View {
        let r: CGFloat = 86
        let gold = bezelGold.opacity(0.22)
        let teal = tealEmerald.opacity(0.18)
        return ZStack {
            // Octagram star
            ForEach(0..<2, id: \.self) { i in
                Rectangle()
                    .stroke(gold, lineWidth: 1.2)
                    .frame(width: r * 1.4142, height: r * 1.4142)
                    .rotationEffect(.degrees(i == 0 ? 0 : 45))
            }
            // Concentric circles
            Circle().stroke(teal, lineWidth: 1).frame(width: r * 2, height: r * 2)
            Circle().stroke(gold, lineWidth: 1).frame(width: r * 1.5, height: r * 1.5)
            Circle().stroke(teal, lineWidth: 1).frame(width: r * 1.08, height: r * 1.08)
            Circle().stroke(gold, style: StrokeStyle(lineWidth: 1, dash: [2, 3])).frame(width: r * 0.62, height: r * 0.62)
            // Radial spokes every 22.5 degrees
            ForEach(0..<16, id: \.self) { i in
                Rectangle()
                    .fill(teal)
                    .frame(width: 0.8, height: r * 0.62)
                    .offset(y: -r * 0.5)
                    .rotationEffect(.degrees(Double(i) * 22.5))
            }
        }
        .allowsHitTesting(false)
    }

    /// 360 degree ticks hugging the rim: silver every 1 degree, gold every 5, bold every 10/30.
    /// When aligned the whole bezel lights up emerald / gold.
    private func bezelTicks() -> some View {
        let lit = isAligned
        let silver = bezelSilver
        let gold = bezelGold
        let emeraldColor = tealEmerald
        return Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer: CGFloat = 140

            for deg in 0..<360 {
                let is30 = deg % 30 == 0
                let is10 = deg % 10 == 0
                let is5 = deg % 5 == 0
                let length: CGFloat = is30 ? 15 : (is10 ? 11 : (is5 ? 8 : 4))
                let color: Color
                let width: CGFloat
                if is30 {
                    color = lit ? gold.opacity(0.95) : gold.opacity(0.75)
                    width = 2
                } else if is5 {
                    color = lit ? emeraldColor.opacity(0.9) : gold.opacity(0.35)
                    width = is10 ? 1.3 : 1
                } else {
                    color = lit ? emeraldColor.opacity(0.55) : silver.opacity(0.32)
                    width = 0.6
                }
                let a = (Double(deg) - 90) * .pi / 180
                var path = Path()
                path.move(to: CGPoint(x: center.x + outer * CGFloat(cos(a)), y: center.y + outer * CGFloat(sin(a))))
                path.addLine(to: CGPoint(x: center.x + (outer - length) * CGFloat(cos(a)), y: center.y + (outer - length) * CGFloat(sin(a))))
                context.stroke(path, with: .color(deg == 0 ? Color.red.opacity(0.9) : color), lineWidth: width)
            }
        }
        .frame(width: 284, height: 284)
        .allowsHitTesting(false)
    }

    private func bezelNumeral(degrees: Int) -> some View {
        Text("\(degrees)")
            .font(.system(size: 9, weight: .semibold, design: .monospaced))
            .foregroundStyle(isAligned ? tealEmerald : bezelSilver.opacity(0.8))
            .offset(y: -112)
            .rotationEffect(.degrees(Double(degrees)))
    }

    private func cardinalLabel(_ title: String, angle: Double, color: Color) -> some View {
        VStack {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .padding(.top, 50)
            Spacer()
        }
        .frame(width: 284, height: 284)
        .rotationEffect(.degrees(angle))
    }

    private func qiblaNeedle(accent: Color) -> some View {
        VStack(spacing: 0) {
            ZStack {
                // Luminous gold-emerald radial glow behind the Kaaba pointer
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [goldAccent.opacity(0.75), emerald.opacity(0.45), .clear],
                            center: .center,
                            startRadius: 2,
                            endRadius: 34
                        )
                    )
                    .frame(width: 68, height: 68)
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
                if isAligned {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(4)
                        .background(emerald, in: Circle())
                } else {
                    Circle()
                        .fill(goldAccent)
                        .frame(width: 8, height: 8)
                }

                Text(
                    isAligned
                    ? "Aligned with Qibla"
                    : "Rotate device until the Qibla needle aligns with the top marker (Heading: \(Int(activeHeading.rounded()))°)"
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(isAligned ? emerald : secondaryText)
                .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                (isAligned ? emerald : primaryText).opacity(isAligned ? 0.18 : 0.10),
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
