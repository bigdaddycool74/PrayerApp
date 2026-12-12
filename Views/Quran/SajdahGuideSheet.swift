import SwiftUI

/// Sleek dark-OLED bottom sheet displaying authentic Sajdah al-Tilawah supplications and ruling note.
struct SajdahGuideSheet: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.dismiss) private var dismiss

    private let warmGold = Color(red: 0.831, green: 0.686, blue: 0.216) // #D4AF37

    var body: some View {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)

        ZStack {
            bg.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack(alignment: .center) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(warmGold.opacity(0.16))
                                .frame(width: 36, height: 36)
                            Text("۩")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(warmGold)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(QuranSajdahCatalog.guideTitle)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(primaryText)
                            Text(QuranSajdahCatalog.guideSubtitle)
                                .font(.caption)
                                .foregroundStyle(warmGold)
                        }
                    }

                    Spacer()

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(secondaryText)
                            .frame(width: 30, height: 30)
                            .background(card, in: Circle())
                            .overlay(Circle().stroke(border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 12)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        // Ruling Note Banner
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "info.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(warmGold)
                                .padding(.top, 1)

                            Text(QuranSajdahCatalog.rulingNote)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(primaryText.opacity(0.88))
                                .lineSpacing(2.5)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(warmGold.opacity(isDark ? 0.12 : 0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(warmGold.opacity(0.35), lineWidth: 0.9)
                        )

                        // Supplication Cards
                        ForEach(QuranSajdahCatalog.allSupplications) { sup in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(sup.label.uppercased())
                                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                                        .tracking(0.8)
                                        .foregroundStyle(warmGold)
                                    Spacer()
                                }

                                Text(sup.arabic)
                                    .font(.system(size: 21, weight: .medium, design: .serif))
                                    .foregroundStyle(primaryText)
                                    .multilineTextAlignment(.trailing)
                                    .lineSpacing(8)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                    .environment(\.layoutDirection, .rightToLeft)

                                Text(sup.transliteration)
                                    .font(.caption.italic())
                                    .foregroundStyle(warmGold.opacity(isDark ? 0.90 : 0.85))
                                    .lineSpacing(2)

                                Text(sup.translation)
                                    .font(.caption)
                                    .foregroundStyle(secondaryText)
                                    .lineSpacing(2.5)

                                Text(sup.source)
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(secondaryText.opacity(0.85))
                                    .padding(.top, 2)
                            }
                            .padding(15)
                            .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(border, lineWidth: 1)
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    SajdahGuideSheet()
        .environmentObject(ThemeManager())
}
#endif
