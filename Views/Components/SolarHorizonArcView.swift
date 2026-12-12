import SwiftUI

// MARK: - Sky Phase (hero card atmosphere)

/// Ultra-dark, OLED-friendly sky phases mapped 1:1 onto the six prayer slots.
/// Intended for the hero card background only.
enum SkyPhase: CaseIterable, Identifiable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha

    var id: Self { self }

    init(slot: PrayerSlot) {
        switch slot {
        case .fajr: self = .fajr
        case .sunrise: self = .sunrise
        case .dhuhr: self = .dhuhr
        case .asr: self = .asr
        case .maghrib: self = .maghrib
        case .isha: self = .isha
        }
    }

    /// Index along the horizon curve (0 = Fajr ... 5 = Isha).
    var index: Int {
        switch self {
        case .fajr: return 0
        case .sunrise: return 1
        case .dhuhr: return 2
        case .asr: return 3
        case .maghrib: return 4
        case .isha: return 5
        }
    }

    /// Night phases show a moon orb; day phases show a sun orb.
    var isNight: Bool { self == .fajr || self == .isha }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var colors: [Color] {
        switch self {
        case .fajr:     // pre-dawn indigo
            return [Color(red: 0.04, green: 0.05, blue: 0.14), Color(red: 0.10, green: 0.09, blue: 0.26)]
        case .sunrise:  // warm dawn slate / gold
            return [Color(red: 0.08, green: 0.09, blue: 0.12), Color(red: 0.31, green: 0.22, blue: 0.10)]
        case .dhuhr:    // crisp charcoal
            return [Color(red: 0.06, green: 0.07, blue: 0.08), Color(red: 0.13, green: 0.14, blue: 0.16)]
        case .asr:      // crisp charcoal, a touch warmer
            return [Color(red: 0.07, green: 0.07, blue: 0.07), Color(red: 0.16, green: 0.14, blue: 0.12)]
        case .maghrib:  // dusk amber-plum
            return [Color(red: 0.17, green: 0.06, blue: 0.15), Color(red: 0.36, green: 0.18, blue: 0.09)]
        case .isha:     // obsidian navy
            return [Color(red: 0.01, green: 0.02, blue: 0.05), Color(red: 0.04, green: 0.07, blue: 0.16)]
        }
    }

    var orbColor: Color {
        switch self {
        case .fajr, .isha: return Color(red: 0.80, green: 0.85, blue: 1.0)
        case .sunrise: return Color(red: 1.0, green: 0.78, blue: 0.38)
        case .dhuhr: return Color(red: 1.0, green: 0.92, blue: 0.70)
        case .asr: return Color(red: 1.0, green: 0.84, blue: 0.52)
        case .maghrib: return Color(red: 1.0, green: 0.62, blue: 0.34)
        }
    }
}

// MARK: - Solar Horizon Arc

/// Compact, low-profile horizon curve (fixed 38pt tall) with tick marks for the six
/// prayer times and a glowing sun / moon orb that tracks progress through the day.
struct SolarHorizonArcView: View {
    static let height: CGFloat = 38

    /// The prayer window currently active.
    let phase: SkyPhase
    /// Progress (0...1) through the active window.
    let windowProgress: Double
    /// Color used for the elapsed portion of the curve.
    var accent: Color = .white
    var lineColor: Color = .white.opacity(0.18)

    private let arcRise: CGFloat = 24
    private let baseInset: CGFloat = 6
    private let edgeInset: CGFloat = 8

    /// Normalised x positions (0...1) of the six ticks.
    private func tickPosition(_ i: Int) -> Double { 0.04 + 0.92 * Double(i) / 5.0 }

    private var orbPosition: Double {
        let p = min(1, max(0, windowProgress))
        let start = tickPosition(phase.index)
        let end = phase.index < 5 ? tickPosition(phase.index + 1) : 1.0
        return start + (end - start) * p
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let baseY = geo.size.height - baseInset

            let point: (Double) -> CGPoint = { t in
                let x = edgeInset + (w - edgeInset * 2) * CGFloat(t)
                let y = baseY - arcRise * CGFloat(4 * t * (1 - t))
                return CGPoint(x: x, y: y)
            }

            ZStack {
                // Horizon baseline
                Path { p in
                    p.move(to: CGPoint(x: 0, y: baseY + 3))
                    p.addLine(to: CGPoint(x: w, y: baseY + 3))
                }
                .stroke(lineColor.opacity(0.6), lineWidth: 0.5)

                // Full shallow curve
                Path { p in
                    p.move(to: point(0))
                    for step in 1...48 { p.addLine(to: point(Double(step) / 48)) }
                }
                .stroke(lineColor, style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 3]))

                // Elapsed curve
                Path { p in
                    p.move(to: point(0))
                    let steps = max(1, Int(48 * orbPosition))
                    for step in 1...steps { p.addLine(to: point(orbPosition * Double(step) / Double(steps))) }
                }
                .stroke(
                    LinearGradient(colors: [accent.opacity(0.25), accent.opacity(0.9)], startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                )

                // Prayer ticks
                ForEach(0..<6, id: \.self) { i in
                    let t = tickPosition(i)
                    let pt = point(t)
                    let passed = t <= orbPosition
                    Capsule()
                        .fill(passed ? accent.opacity(0.9) : Color.white.opacity(0.35))
                        .frame(width: 1.4, height: i == phase.index ? 8 : 5)
                        .position(x: pt.x, y: pt.y + 4)
                }

                // Glowing orb
                let o = point(orbPosition)
                ZStack {
                    Circle()
                        .fill(phase.orbColor.opacity(0.28))
                        .frame(width: 22, height: 22)
                        .blur(radius: 5)
                    Circle()
                        .fill(phase.orbColor)
                        .frame(width: 9, height: 9)
                        .shadow(color: phase.orbColor.opacity(0.9), radius: 5)
                }
                .position(o)
                .animation(.smooth(duration: 0.6), value: orbPosition)
            }
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Solar progress")
        .accessibilityValue("\(Int(min(1, max(0, windowProgress)) * 100)) percent through current prayer window")
    }
}

#if DEBUG
#Preview {
    VStack(spacing: 12) {
        ForEach(SkyPhase.allCases) { phase in
            SolarHorizonArcView(phase: phase, windowProgress: 0.5, accent: .green)
                .padding(.horizontal, 18)
                .background(phase.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    .padding()
    .background(Color.black)
}
#endif
