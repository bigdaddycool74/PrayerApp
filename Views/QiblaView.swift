import SwiftUI

struct QiblaView: View {
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    @State private var simulatedHeading: Double = 58.0
    @State private var useSimulatedCompass: Bool = false

    private let goldAccent = Color(red: 0.93, green: 0.78, blue: 0.42)

    private var activeHeading: Double {
        useSimulatedCompass ? simulatedHeading : locationManager.headingDegrees
    }

    private var qiblaBearing: Double {
        locationManager.qiblaBearing
    }

    private var isAligned: Bool {
        let diff = abs((qiblaBearing - activeHeading + 540).truncatingRemainder(dividingBy: 360) - 180)
        return diff <= 4.0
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

                simulatorCalibrationControl(card: card, secondaryText: secondaryText, accent: accent)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.9), trigger: isAligned)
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
            Circle()
                .stroke(
                    isAligned ? accent.opacity(0.8) : border,
                    lineWidth: isAligned ? 3 : 1.5
                )
                .frame(width: 300, height: 300)
                .shadow(color: isAligned ? accent.opacity(0.5) : .clear, radius: 24)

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
            .rotationEffect(.degrees(-activeHeading))
            .animation(.interpolatingSpring(stiffness: 120, damping: 18), value: activeHeading)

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

    // MARK: - Interactive Compass Simulator

    private func simulatorCalibrationControl(card: Color, secondaryText: Color, accent: Color) -> some View {
        VStack(spacing: 8) {
            Toggle(isOn: $useSimulatedCompass) {
                Text("Interactive Heading Simulator")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(secondaryText)
            }
            .tint(accent)

            if useSimulatedCompass {
                HStack(spacing: 12) {
                    Text("0°")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(secondaryText)
                    Slider(value: $simulatedHeading, in: 0...360, step: 1)
                        .tint(accent)
                    Text("360°")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(secondaryText)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(card.opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

#if DEBUG
#Preview {
    QiblaView()
        .environmentObject(LocationManager())
        .environmentObject(ThemeManager())
}
#endif
