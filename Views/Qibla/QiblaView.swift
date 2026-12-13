import SwiftUI
import UIKit

struct QiblaView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    private let goldAccent = Color(red: 0.831, green: 0.686, blue: 0.216)  // #D4AF37
    private let emerald = Color(red: 0.063, green: 0.725, blue: 0.506)     // #10B981
    private let northRed = Color(red: 0.96, green: 0.36, blue: 0.36)

    /// Precision lock window: within ±2° of the Kaaba bearing.
    private static let lockToleranceDegrees: Double = 2.0
    private static let hapticDebounce: TimeInterval = 1.2

    private var activeHeading: Double {
        locationManager.headingDegrees
    }

    private var qiblaBearing: Double {
        locationManager.qiblaBearing
    }

    private var isAligned: Bool {
        abs(locationManager.angularDeltaToQibla) <= Self.lockToleranceDegrees
    }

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
        hapticGenerator.impactOccurred(intensity: 0.85)
    }

    var body: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        ZStack {
            bg.ignoresSafeArea()

            // Subtle calm ambient glow when facing Makkah
            if isAligned {
                RadialGradient(
                    colors: [emerald.opacity(0.20), goldAccent.opacity(0.08), .clear],
                    center: .center,
                    startRadius: 24,
                    endRadius: 340
                )
                .ignoresSafeArea()
                .transition(.opacity)
            }

            GeometryReader { geo in
                let dialDiameter = min(max(geo.size.width - 56, 268), 340)

                VStack(spacing: 24) {
                    topLocationPill(card: card, primaryText: primaryText, border: border, accent: accent)

                    Spacer(minLength: 0)

                    minimalistCompassDial(
                        diameter: dialDiameter,
                        bg: bg,
                        card: card,
                        primaryText: primaryText,
                        border: border
                    )

                    directionalGuidance(primaryText: primaryText)
                        .padding(.top, 10)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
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
        .animation(.easeInOut(duration: 0.32), value: isAligned)
    }

    // MARK: - Minimalist Top Location Pill

    private func topLocationPill(card: Color, primaryText: Color, border: Color, accent: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "location.north.line.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(isAligned ? emerald : accent)

            Text(locationManager.cityName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(primaryText)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(card, in: Capsule())
        .overlay(Capsule().stroke(isAligned ? emerald.opacity(0.45) : border, lineWidth: 1))
    }

    // MARK: - Calm Minimalist Compass Dial

    private func minimalistCompassDial(
        diameter d: CGFloat,
        bg: Color,
        card: Color,
        primaryText: Color,
        border: Color
    ) -> some View {
        let radius = d / 2
        let cardinalRadius = radius - 30
        let kaabaRimRadius = radius - 6

        return ZStack {
            // Soft outer halo when aligned
            Circle()
                .stroke(
                    AngularGradient(
                        colors: [emerald, goldAccent, emerald, goldAccent, emerald],
                        center: .center
                    ),
                    lineWidth: 8
                )
                .frame(width: d + 6, height: d + 6)
                .blur(radius: 14)
                .opacity(isAligned ? 0.80 : 0)

            // Main dial surface
            Circle()
                .fill(card)
                .frame(width: d, height: d)

            // Crisp outer bezel ring
            Circle()
                .stroke(
                    isAligned
                        ? AnyShapeStyle(
                            AngularGradient(
                                colors: [emerald, goldAccent, emerald, goldAccent, emerald],
                                center: .center
                            )
                        )
                        : AnyShapeStyle(primaryText.opacity(0.14)),
                    lineWidth: isAligned ? 3.5 : 1.8
                )
                .frame(width: d, height: d)
                .shadow(color: isAligned ? emerald.opacity(0.40) : .clear, radius: 14)

            // Subtle inner guide ring
            Circle()
                .stroke(primaryText.opacity(0.06), lineWidth: 1)
                .frame(width: d * 0.64, height: d * 0.64)

            // Fixed 12-o'clock device heading marker
            Capsule()
                .fill(isAligned ? emerald : primaryText.opacity(0.85))
                .frame(width: 4, height: 16)
                .offset(y: -(radius + 12))

            // Rotating compass plane (Cardinals + Qibla pointer + Kaaba rim marker)
            ZStack {
                // Clean cardinal markers only (N, E, S, W)
                cardinalMarker("N", angle: 0, radius: cardinalRadius, color: northRed)
                cardinalMarker("E", angle: 90, radius: cardinalRadius, color: primaryText.opacity(0.85))
                cardinalMarker("S", angle: 180, radius: cardinalRadius, color: primaryText.opacity(0.85))
                cardinalMarker("W", angle: 270, radius: cardinalRadius, color: primaryText.opacity(0.85))

                // Qibla directional pointer + Kaaba marker at Qibla bearing
                ZStack {
                    // Clean pointer shaft from center toward Kaaba
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [isAligned ? emerald : goldAccent, (isAligned ? emerald : goldAccent).opacity(0.12)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 3.5, height: radius - 52)
                        .offset(y: -((radius - 52) / 2 + 24))

                    // Crisp Kaaba marker positioned on the compass rim
                    kaabaMarker()
                        .offset(y: -kaabaRimRadius)
                }
                .rotationEffect(.degrees(qiblaBearing))
            }
            .frame(width: d, height: d)
            .rotationEffect(.degrees(-displayHeading))
            .animation(.interpolatingSpring(stiffness: 115, damping: 18), value: displayHeading)

            // Clean center compass hub
            ZStack {
                Circle()
                    .fill(bg)
                    .frame(width: 64, height: 64)
                    .overlay(
                        Circle()
                            .stroke(isAligned ? emerald : border, lineWidth: isAligned ? 2 : 1.2)
                    )
                    .shadow(color: isAligned ? emerald.opacity(0.30) : .clear, radius: 10)

                Image(systemName: isAligned ? "checkmark" : "location.north.fill")
                    .font(.system(size: isAligned ? 22 : 20, weight: .bold))
                    .foregroundStyle(isAligned ? emerald : goldAccent)
                    .rotationEffect(.degrees(isAligned ? 0 : (qiblaBearing - displayHeading)))
                    .animation(.interpolatingSpring(stiffness: 115, damping: 18), value: displayHeading)
            }
        }
    }

    private func cardinalMarker(_ title: String, angle: Double, radius: CGFloat, color: Color) -> some View {
        Text(title)
            .font(.system(size: title == "N" ? 18 : 16, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .rotationEffect(.degrees(displayHeading - angle))
            .animation(.interpolatingSpring(stiffness: 115, damping: 18), value: displayHeading)
            .offset(y: -radius)
            .rotationEffect(.degrees(angle))
    }

    /// Minimalist Kaaba emblem (obsidian cube with gold Kiswah band) with subtle glow when aligned.
    private func kaabaMarker() -> some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [(isAligned ? emerald : goldAccent).opacity(0.55), .clear],
                        center: .center,
                        startRadius: 2,
                        endRadius: 23
                    )
                )
                .frame(width: 46, height: 46)

            Circle()
                .fill(isAligned ? emerald : goldAccent)
                .frame(width: 32, height: 32)
                .shadow(color: (isAligned ? emerald : goldAccent).opacity(0.55), radius: 7)

            // Stylized Kaaba cube with gold Kiswah stripe
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(Color(red: 0.08, green: 0.09, blue: 0.11))
                    .frame(width: 16, height: 16)

                Rectangle()
                    .fill(goldAccent)
                    .frame(width: 16, height: 2.5)
                    .padding(.top, 4)
            }
            .rotationEffect(.degrees(displayHeading - qiblaBearing))
            .animation(.interpolatingSpring(stiffness: 115, damping: 18), value: displayHeading)
        }
    }

    // MARK: - Directional Guidance

    private var guidanceStateKey: Int {
        if isAligned { return 0 }
        return locationManager.angularDeltaToQibla > 0 ? 1 : -1
    }

    private func directionalGuidance(primaryText: Color) -> some View {
        let turnRight = locationManager.angularDeltaToQibla > 0

        return VStack(spacing: 6) {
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
