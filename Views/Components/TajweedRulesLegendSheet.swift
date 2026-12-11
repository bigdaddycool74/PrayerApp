import SwiftUI

// MARK: - Tajweed Rules Color Legend Sheet

struct TajweedRulesLegendSheet: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)

        NavigationStack {
            ZStack {
                bg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ForEach(TajweedRuleLegend.allCases) { rule in
                            HStack(alignment: .top, spacing: 14) {
                                Circle()
                                    .fill(rule.swiftUIColor(isDark: isDark))
                                    .frame(width: 16, height: 16)
                                    .padding(.top, 3)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(rule.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                    Text(rule.description)
                                        .font(.caption)
                                        .foregroundStyle(secondaryText)
                                }
                                Spacer()
                            }
                            .padding(16)
                            .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(border, lineWidth: 1)
                            )
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Tajweed Rules")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
