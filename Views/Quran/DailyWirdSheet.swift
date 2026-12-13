import SwiftUI

/// Clean medium-detent bottom sheet for logging daily Quran Wird pages, adjusting the daily page goal,
/// viewing the active reading streak, and tracking/resetting overall 30-Juz Mushaf Khatmah progress.
struct DailyWirdSheet: View {
    @EnvironmentObject private var quranManager: QuranManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.dismiss) private var dismiss

    @State private var isShowingResetConfirmation: Bool = false

    private let warmGold = Color(red: 0.831, green: 0.686, blue: 0.216) // #D4AF37

    var body: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        let pagesToday = quranManager.pagesReadToday
        let goal = quranManager.dailyPageGoal
        let progress = quranManager.dailyWirdFraction
        let streak = quranManager.readingStreakDays
        let khatmahJuz = quranManager.khatmahJuzCompleted
        let khatmahPercent = quranManager.khatmahPercent
        let khatmahFraction = quranManager.khatmahFraction

        ZStack {
            bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Daily Wird & Khatmah")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(primaryText)
                            Text("Track your daily reading goal & Mushaf progress")
                                .font(.caption)
                                .foregroundStyle(secondaryText)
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

                    // Today's Pages Read Card + "+1 Page" Quick Log
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .stroke(primaryText.opacity(0.10), lineWidth: 5.5)
                                .frame(width: 56, height: 56)

                            Circle()
                                .trim(from: 0, to: progress)
                                .stroke(
                                    LinearGradient(
                                        colors: [warmGold, accent],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                                )
                                .frame(width: 56, height: 56)
                                .rotationEffect(.degrees(-90))
                                .animation(.snappy(duration: 0.3), value: progress)

                            Image(systemName: pagesToday >= goal ? "checkmark" : "book.pages.fill")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(pagesToday >= goal ? accent : warmGold)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(pagesToday) / \(goal) Pages")
                                .font(.headline.weight(.bold).monospacedDigit())
                                .foregroundStyle(primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .contentTransition(.numericText())

                            HStack(spacing: 5) {
                                Image(systemName: "flame.fill")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(warmGold)
                                Text("\(streak)-Day Streak")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(secondaryText)
                                    .lineLimit(1)
                            }
                        }
                        .layoutPriority(1)

                        Spacer(minLength: 6)

                        Button {
                            withAnimation(.snappy(duration: 0.22)) {
                                quranManager.logManualPageRead()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.caption.weight(.bold))
                                Text("1 Page")
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8.5)
                            .background(warmGold, in: Capsule())
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.impact(weight: .light), trigger: pagesToday)
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                // Daily Goal Stepper (- / +)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Daily Page Goal")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(primaryText)
                        Text("Recommended: 4 pages/day (1 Juz every 5 days)")
                            .font(.caption2)
                            .foregroundStyle(secondaryText)
                    }

                    Spacer()

                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                quranManager.dailyPageGoal = max(1, goal - 1)
                            }
                        } label: {
                            Image(systemName: "minus")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(goal <= 1 ? secondaryText.opacity(0.35) : primaryText)
                                .frame(width: 32, height: 32)
                                .background(primaryText.opacity(0.07), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(goal <= 1)

                        Text("\(goal)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(warmGold)
                            .frame(minWidth: 24)
                            .contentTransition(.numericText())

                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                quranManager.dailyPageGoal = min(30, goal + 1)
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(goal >= 30 ? secondaryText.opacity(0.35) : primaryText)
                                .frame(width: 32, height: 32)
                                .background(primaryText.opacity(0.07), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(goal >= 30)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(border, lineWidth: 1)
                )

                // Overall Mushaf Khatmah Progress + Reset Button
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Overall Khatmah")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(primaryText)
                            Text("\(khatmahJuz) / 30 Juz • \(khatmahPercent)% (\(quranManager.khatmahPagesCompleted)/\(QuranManager.totalMushafPages) pages)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(secondaryText)
                        }

                        Spacer()

                        Button {
                            isShowingResetConfirmation = true
                        } label: {
                            Text("Reset Khatmah")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.red.opacity(0.85))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.red.opacity(0.10), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(primaryText.opacity(0.10))
                                .frame(height: 6)

                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [warmGold, accent],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(6, geo.size.width * khatmahFraction), height: 6)
                                .animation(.snappy(duration: 0.3), value: khatmahFraction)
                        }
                    }
                    .frame(height: 6)
                }
                .padding(16)
                .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(border, lineWidth: 1)
                )
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 28)
            }
        }
        .alert("Reset Khatmah Progress?", isPresented: $isShowingResetConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Reset Khatmah", role: .destructive) {
                withAnimation(.snappy(duration: 0.25)) {
                    quranManager.resetKhatmah()
                }
            }
        } message: {
            Text("This will reset your overall Mushaf Khatmah progress back to 0 / 30 Juz while keeping your daily reading streak intact.")
        }
    }
}

#if DEBUG
#Preview {
    DailyWirdSheet()
        .environmentObject(QuranManager())
        .environmentObject(ThemeManager())
}
#endif
