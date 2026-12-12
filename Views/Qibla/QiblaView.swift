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

            GeometryReader { geo in
                let dialScale = min(max(geo.size.width - 24, 280), 366) / 300.0

                VStack(spacing: 24) {
                    topStatusHeader(card: card, primaryText: primaryText, border: border, accent: accent)

                    Spacer(minLength: 0)

                    compassDial(
                        scale: dialScale,
                        bg: bg,
                        card: card,
                        primaryText: primaryText,
                        secondaryText: secondaryText,
                        border: border,
                        accent: accent
                    )

                    pillarsDirectionalGuidance(primaryText: primaryText, secondaryText: secondaryText, accent: accent)
                        .padding(.top, 8)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 16)
            }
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

    private func topStatusHeader(card: Color, primaryText: Color, border: Color, accent: Color) -> some View {
        HStack {
            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "location.north.line.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                Text(locationManager.cityName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(primaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(card, in: Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 1))

            Spacer()
        }
    }

    // MARK: - Compass Dial

    private func compassDial(
        scale s: CGFloat,
        bg: Color,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        ZStack {
            // Soft emerald-gold outer halo when locked on the Kaaba
            Circle()
                .stroke(
                    AngularGradient(
                        colors: [emerald, goldAccent, emerald, goldAccent, emerald],
                        center: .center
                    ),
                    lineWidth: 7
                )
                .frame(width: 304 * s, height: 304 * s)
                .blur(radius: 12)
                .opacity(isAligned ? 0.9 : 0)

            // Outer bezel ring: gold double-rule at rest, full emerald-gold light-up when aligned
            Circle()
                .stroke(
                    isAligned
                        ? AnyShapeStyle(AngularGradient(colors: [emerald, goldAccent, emerald, goldAccent, emerald], center: .center))
                        : AnyShapeStyle(bezelGold.opacity(0.35)),
                    lineWidth: isAligned ? 5.5 : 2.2
                )
                .frame(width: 300 * s, height: 300 * s)
                .shadow(color: isAligned ? emerald.opacity(0.55) : .clear, radius: 16)
            Circle()
                .stroke(bezelSilver.opacity(isAligned ? 0.0 : 0.28), lineWidth: 0.9)
                .frame(width: 294 * s, height: 294 * s)

            Circle()
                .fill(card)
                .frame(width: 284 * s, height: 284 * s)

            VStack(spacing: 0) {
                Capsule()
                    .fill(isAligned ? accent : primaryText)
                    .frame(width: 4.5, height: 20)
                    .offset(y: -152 * s)
                Spacer()
            }
            .frame(width: 300 * s, height: 300 * s)

            ZStack {
                // Inner astrolabe: Rub el Hizb octagram + concentric gold / emerald-teal linework
                astrolabeLinework(scale: s)

                // Outer bezel: crisp 0-360 degree ticks (gold + silver) with numerals every 30 degrees
                bezelTicks(scale: s)
                ForEach(0..<12, id: \.self) { i in
                    bezelNumeral(degrees: i * 30, scale: s)
                }

                cardinalLabel("N", angle: 0, color: .red.opacity(0.9), scale: s)
                cardinalLabel("E", angle: 90, color: primaryText.opacity(0.72), scale: s)
                cardinalLabel("S", angle: 180, color: primaryText.opacity(0.72), scale: s)
                cardinalLabel("W", angle: 270, color: primaryText.opacity(0.72), scale: s)

                qiblaNeedle(accent: accent, scale: s)
                    .rotationEffect(.degrees(qiblaBearing))
            }
            .rotationEffect(.degrees(-displayHeading))
            .animation(.interpolatingSpring(stiffness: 120, damping: 18), value: displayHeading)

            ZStack {
                Circle()
                    .fill(bg)
                    .frame(width: 78, height: 78)
                    .overlay(
                        Circle()
                            .stroke(isAligned ? accent : border, lineWidth: 1.6)
                    )

                VStack(spacing: 2) {
                    Image(systemName: isAligned ? "checkmark.seal.fill" : "cube.fill")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(isAligned ? accent : goldAccent)

                    Text("KAABA")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.3)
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
    private func astrolabeLinework(scale s: CGFloat) -> some View {
        let r: CGFloat = 86 * s
        let gold = bezelGold.opacity(0.24)
        let teal = tealEmerald.opacity(0.20)
        return ZStack {
            // Octagram star
            ForEach(0..<2, id: \.self) { i in
                Rectangle()
                    .stroke(gold, lineWidth: 1.3)
                    .frame(width: r * 1.4142, height: r * 1.4142)
                    .rotationEffect(.degrees(i == 0 ? 0 : 45))
            }
            // Concentric circles
            Circle().stroke(teal, lineWidth: 1.1).frame(width: r * 2, height: r * 2)
            Circle().stroke(gold, lineWidth: 1.1).frame(width: r * 1.5, height: r * 1.5)
            Circle().stroke(teal, lineWidth: 1.1).frame(width: r * 1.08, height: r * 1.08)
            Circle().stroke(gold, style: StrokeStyle(lineWidth: 1.1, dash: [2.5, 3.5])).frame(width: r * 0.62, height: r * 0.62)
            // Radial spokes every 22.5 degrees
            ForEach(0..<16, id: \.self) { i in
                Rectangle()
                    .fill(teal)
                    .frame(width: 0.9, height: r * 0.62)
                    .offset(y: -r * 0.5)
                    .rotationEffect(.degrees(Double(i) * 22.5))
            }
        }
        .allowsHitTesting(false)
    }

    /// 360 degree ticks hugging the rim: silver every 1 degree, gold every 5, bold every 10/30.
    /// When aligned the whole bezel lights up emerald / gold.
    private func bezelTicks(scale s: CGFloat) -> some View {
        let lit = isAligned
        let silver = bezelSilver
        let gold = bezelGold
        let emeraldColor = tealEmerald
        let diameter = 284 * s
        return Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer: CGFloat = 140 * s

            for deg in 0..<360 {
                let is30 = deg % 30 == 0
                let is10 = deg % 10 == 0
                let is5 = deg % 5 == 0
                let length: CGFloat = (is30 ? 15 : (is10 ? 11 : (is5 ? 8 : 4))) * s
                let color: Color
                let width: CGFloat
                if is30 {
                    color = lit ? gold.opacity(0.95) : gold.opacity(0.78)
                    width = 2.2
                } else if is5 {
                    color = lit ? emeraldColor.opacity(0.9) : gold.opacity(0.38)
                    width = is10 ? 1.4 : 1.05
                } else {
                    color = lit ? emeraldColor.opacity(0.55) : silver.opacity(0.34)
                    width = 0.65
                }
                let a = (Double(deg) - 90) * .pi / 180
                var path = Path()
                path.move(to: CGPoint(x: center.x + outer * CGFloat(cos(a)), y: center.y + outer * CGFloat(sin(a))))
                path.addLine(to: CGPoint(x: center.x + (outer - length) * CGFloat(cos(a)), y: center.y + (outer - length) * CGFloat(sin(a))))
                context.stroke(path, with: .color(deg == 0 ? Color.red.opacity(0.9) : color), lineWidth: width)
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
    }

    private func bezelNumeral(degrees: Int, scale s: CGFloat) -> some View {
        Text("\(degrees)")
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(isAligned ? tealEmerald : bezelSilver.opacity(0.82))
            .offset(y: -112 * s)
            .rotationEffect(.degrees(Double(degrees)))
    }

    private func cardinalLabel(_ title: String, angle: Double, color: Color, scale s: CGFloat) -> some View {
        VStack {
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .padding(.top, 50 * s)
            Spacer()
        }
        .frame(width: 284 * s, height: 284 * s)
        .rotationEffect(.degrees(angle))
    }

    private func qiblaNeedle(accent: Color, scale s: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack {
                // Luminous gold-emerald radial glow behind the Kaaba pointer
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [goldAccent.opacity(0.75), emerald.opacity(0.45), .clear],
                            center: .center,
                            startRadius: 2,
                            endRadius: 34 * s
                        )
                    )
                    .frame(width: 68 * s, height: 68 * s)
                Circle()
                    .fill(isAligned ? accent : goldAccent)
                    .frame(width: 28, height: 28)
                    .shadow(color: (isAligned ? accent : goldAccent).opacity(0.6), radius: 10)

                Image(systemName: "location.north.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black)
            }
            .offset(y: -15 * s)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [isAligned ? accent : goldAccent, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 3.4, height: 85 * s)
                .offset(y: -10 * s)

            Spacer()
        }
        .frame(width: 284 * s, height: 284 * s)
    }

    // MARK: - Pillars-Style Directional Guidance

    private var guidanceStateKey: Int {
        if isAligned { return 0 }
        return locationManager.angularDeltaToQibla > 0 ? 1 : -1
    }

    private func pillarsDirectionalGuidance(primaryText: Color, secondaryText: Color, accent: Color) -> some View {
        let delta = locationManager.angularDeltaToQibla
        let turnRight = delta > 0

        return VStack(spacing: 8) {
            if isAligned {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(emerald)

                    (
                        Text("You're facing ")
                            .foregroundStyle(primaryText) +
                        Text("Makkah")
                            .foregroundStyle(goldAccent)
                    )
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                }
                .multilineTextAlignment(.center)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                HStack(spacing: 10) {
                    if !turnRight {
                        Image(systemName: "arrow.turn.up.left")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(goldAccent)
                    }

                    Text(turnRight ? "Turn to your right" : "Turn to your left")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(primaryText)

                    if turnRight {
                        Image(systemName: "arrow.turn.up.right")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(goldAccent)
                    }
                }
                .multilineTextAlignment(.center)
                .transition(.opacity)
            }
        }
        .frame(minHeight: 44)
        .animation(.easeInOut(duration: 0.22), value: guidanceStateKey)
    }
}

#if DEBUG
#Preview {
    QiblaView()
        .environmentObject(LocationManager())
        .environmentObject(ThemeManager())
}
#endif
