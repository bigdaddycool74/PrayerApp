import SwiftUI

// MARK: - Cartouche Shape

/// Symmetrical elongated cartouche: flat top/bottom with pointed (lozenge) ends.
struct CartoucheShape: Shape {
    func path(in rect: CGRect) -> Path {
        let tip = min(rect.height / 2, rect.width / 4)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX + tip, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - tip, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX - tip, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + tip, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Eight-pointed star (Rub el Hizb) built from two overlapping squares.
struct EightPointStar: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height) / 1.4142
        var p = Path()
        let square = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
        for angle in [0.0, 45.0] {
            // rotate about the origin first, then translate to the center
            let transform = CGAffineTransform(rotationAngle: angle * .pi / 180)
                .concatenating(CGAffineTransform(translationX: rect.midX, y: rect.midY))
            p.addPath(Path(square).applying(transform))
        }
        return p
    }
}

// MARK: - Geometric Divider

/// Clean, symmetrical Islamic geometric divider: hairlines fading outward from a central
/// eight-pointed star, flanked by small diamonds.
struct IslamicGeometricDivider: View {
    var color: Color = Color(red: 0.93, green: 0.78, blue: 0.42)

    var body: some View {
        HStack(spacing: 8) {
            line(leading: false)
            diamond
            EightPointStar()
                .stroke(color, lineWidth: 1)
                .frame(width: 16, height: 16)
            diamond
            line(leading: true)
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }

    private var diamond: some View {
        Rectangle()
            .fill(color.opacity(0.8))
            .frame(width: 4, height: 4)
            .rotationEffect(.degrees(45))
    }

    private func line(leading: Bool) -> some View {
        LinearGradient(
            colors: [color.opacity(leading ? 0.55 : 0), color.opacity(leading ? 0 : 0.55)],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(height: 1)
    }
}

// MARK: - Surah Header Cartouche

/// Editorial surah header: Arabic title inside a pointed cartouche with a geometric divider beneath.
struct SurahCartoucheHeader: View {
    let arabicTitle: String
    var subtitle: String? = nil
    var gold: Color = Color(red: 0.93, green: 0.78, blue: 0.42)
    var textColor: Color = .white
    var secondaryColor: Color = .gray

    var body: some View {
        VStack(spacing: 8) {
            Text(arabicTitle)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(textColor)
                .padding(.horizontal, 36)
                .padding(.vertical, 8)
                .background(gold.opacity(0.06), in: CartoucheShape())
                .overlay(CartoucheShape().stroke(gold.opacity(0.55), lineWidth: 1))
                .overlay(
                    CartoucheShape()
                        .inset(by: 3)
                        .stroke(gold.opacity(0.22), lineWidth: 0.6)
                )

            IslamicGeometricDivider(color: gold)
                .frame(maxWidth: 220)

            if let subtitle {
                Text(subtitle)
                    .font(.caption2.weight(.medium))
                    .tracking(0.6)
                    .foregroundStyle(secondaryColor)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Active Verse Spotlight

/// Warm-gold left accent bar and soft tint that marks the ayah/surah currently being recited.
struct ActiveVerseSpotlight: ViewModifier {
    let isActive: Bool
    var cornerRadius: CGFloat = 16
    var gold: Color = Color(red: 0.93, green: 0.78, blue: 0.42)

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(gold.opacity(isActive ? 0.08 : 0))
            )
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(gold)
                    .frame(width: 3)
                    .padding(.vertical, 10)
                    .shadow(color: gold.opacity(0.5), radius: 4)
                    .opacity(isActive ? 1 : 0)
                    .scaleEffect(y: isActive ? 1 : 0.4)
            }
            .animation(.smooth(duration: 0.35), value: isActive)
    }
}

extension View {
    /// Highlights content as the currently playing verse.
    func activeVerseSpotlight(_ isActive: Bool, cornerRadius: CGFloat = 16) -> some View {
        modifier(ActiveVerseSpotlight(isActive: isActive, cornerRadius: cornerRadius))
    }
}

#if DEBUG
#Preview {
    VStack(spacing: 24) {
        SurahCartoucheHeader(arabicTitle: "الفاتحة", subtitle: "MECCAN • 7 AYAHS")
        Text("In the name of God, the Most Gracious")
            .foregroundStyle(.white)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .activeVerseSpotlight(true)
    }
    .padding()
    .background(Color.black)
}
#endif
