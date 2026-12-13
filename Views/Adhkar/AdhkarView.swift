import SwiftUI
import UIKit

struct AdhkarView: View {
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    @State private var selectedPeriod: AdhkarPeriod = .morning
    @State private var hasAutoSelectedPeriod: Bool = false
    @State private var countsByKey: [String: Int] = [:]
    @State private var isSajdahReferenceExpanded: Bool = false

    private let warmGold = Color(red: 0.831, green: 0.686, blue: 0.216) // #D4AF37
    private let emerald = Color(red: 0.063, green: 0.725, blue: 0.506)  // #10B981
    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let mediumHaptic = UIImpactFeedbackGenerator(style: .medium)

    private var todayStorageKey: String {
        "adhkar_counts_\(SharedPrayerCompletionStore.dateKey(for: Date()))"
    }

    private var currentItems: [DhikrItem] {
        AdhkarData.items(for: selectedPeriod)
    }

    private var completedItemsCount: Int {
        currentItems.filter { count(for: $0) >= $0.targetCount }.count
    }

    var body: some View {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        ZStack {
            bg.ignoresSafeArea()

            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    // Top Header + Reset Button
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Adhkar")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(primaryText)
                            Text("\(selectedPeriod.rawValue) • \(completedItemsCount)/\(currentItems.count) Completed")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(completedItemsCount == currentItems.count ? emerald : secondaryText)
                        }

                        Spacer()

                        Button {
                            resetCurrentPeriod()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.caption.weight(.bold))
                                Text("Reset")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(primaryText.opacity(0.88))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(card, in: Capsule())
                            .overlay(Capsule().stroke(border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                    // Morning / Evening Segmented Switcher
                    HStack(spacing: 6) {
                        ForEach(AdhkarPeriod.allCases) { period in
                            let isSelected = selectedPeriod == period
                            Button {
                                withAnimation(.snappy(duration: 0.22)) {
                                    selectedPeriod = period
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: period.systemIcon)
                                        .font(.caption.weight(.semibold))
                                    Text(period.rawValue)
                                        .font(.caption.weight(.bold))
                                }
                                .foregroundStyle(isSelected ? .black : primaryText.opacity(0.82))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    isSelected ? accent : card,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(isSelected ? .clear : border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 10)
                .background(bg)

                // Grouped Adhkar Cards
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("adhkar_top_anchor")

                            LazyVStack(alignment: .leading, spacing: 18) {
                                ForEach(AdhkarCategory.allCases) { category in
                                    let categoryItems = currentItems.filter { $0.category == category }
                                    if !categoryItems.isEmpty {
                                        VStack(alignment: .leading, spacing: 10) {
                                            HStack(spacing: 6) {
                                                Image(systemName: category.systemIcon)
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(warmGold)
                                                Text(category.rawValue.uppercased())
                                                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                                                    .tracking(0.9)
                                                    .foregroundStyle(secondaryText)
                                            }
                                            .padding(.horizontal, 4)

                                            ForEach(categoryItems) { item in
                                                dhikrCard(
                                                    item: item,
                                                    isDark: isDark,
                                                    card: card,
                                                    primaryText: primaryText,
                                                    secondaryText: secondaryText,
                                                    border: border,
                                                    accent: accent
                                                )
                                            }
                                        }
                                    }
                                }

                                // Compact Collapsible Sajdah al-Tilawah Reference Card
                                sajdahReferenceCard(
                                    isDark: isDark,
                                    card: card,
                                    primaryText: primaryText,
                                    secondaryText: secondaryText,
                                    border: border
                                )
                                .padding(.top, 4)
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 6)
                            .padding(.bottom, 104)
                        }
                    }
                    .clipped()
                    .onChange(of: selectedPeriod) { _, _ in
                        withAnimation(.snappy(duration: 0.24)) {
                            proxy.scrollTo("adhkar_top_anchor", anchor: .top)
                        }
                    }
                }
            }
        }
        .onAppear {
            loadCounts()
            lightHaptic.prepare()
            mediumHaptic.prepare()
            if !hasAutoSelectedPeriod {
                selectedPeriod = recommendedPeriod()
                hasAutoSelectedPeriod = true
            }
        }
    }

    // MARK: - Dhikr Card with Tactile Circular Tasbih Ring

    private func dhikrCard(
        item: DhikrItem,
        isDark: Bool,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let current = count(for: item)
        let isDone = current >= item.targetCount
        let progress = min(1.0, Double(current) / Double(max(1, item.targetCount)))

        return Button {
            increment(item)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                // Top Row: Title + Reference + Circular Tasbih Ring
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(isDone ? emerald : primaryText)
                        Text(item.reference)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(secondaryText)
                    }

                    Spacer()

                    ZStack {
                        Circle()
                            .stroke(primaryText.opacity(0.10), lineWidth: 3.5)
                            .frame(width: 48, height: 48)

                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(
                                isDone
                                    ? AnyShapeStyle(LinearGradient(colors: [emerald, warmGold], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    : AnyShapeStyle(warmGold),
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                            )
                            .frame(width: 48, height: 48)
                            .rotationEffect(.degrees(-90))
                            .animation(.snappy(duration: 0.22), value: progress)

                        if isDone {
                            Image(systemName: "checkmark")
                                .font(.system(size: 15, weight: .black))
                                .foregroundStyle(emerald)
                        } else {
                            Text("\(current)/\(item.targetCount)")
                                .font(.system(size: item.targetCount >= 100 ? 9.5 : 11, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .contentTransition(.numericText())
                        }
                    }
                }

                // Arabic Text
                Text(item.arabic)
                    .font(.system(size: 21, weight: .medium, design: .serif))
                    .foregroundStyle(primaryText)
                    .multilineTextAlignment(.trailing)
                    .lineSpacing(8)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .environment(\.layoutDirection, .rightToLeft)

                // Transliteration
                Text(item.transliteration)
                    .font(.caption.italic())
                    .foregroundStyle(warmGold.opacity(isDark ? 0.90 : 0.85))
                    .multilineTextAlignment(.leading)

                // Translation
                Text(item.translation)
                    .font(.caption)
                    .foregroundStyle(secondaryText)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(2.5)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        isDone
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [emerald.opacity(isDark ? 0.14 : 0.10), warmGold.opacity(isDark ? 0.08 : 0.06)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            : AnyShapeStyle(card)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        isDone ? emerald.opacity(0.45) : border,
                        lineWidth: isDone ? 1.2 : 1
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Collapsible Sajdah al-Tilawah Reference Card

    private func sajdahReferenceCard(
        isDark: Bool,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    isSajdahReferenceExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(warmGold.opacity(0.16))
                            .frame(width: 36, height: 36)
                        Text("۩")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(warmGold)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sajdah al-Tilawah Supplication")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(primaryText)
                        Text("Prostration of Recitation • Tap to \(isSajdahReferenceExpanded ? "hide" : "review")")
                            .font(.caption2)
                            .foregroundStyle(secondaryText)
                    }

                    Spacer()

                    Image(systemName: isSajdahReferenceExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(warmGold)
                }
                .padding(16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isSajdahReferenceExpanded {
                VStack(alignment: .leading, spacing: 12) {
                    Divider()
                        .overlay(border)

                    Text(QuranSajdahCatalog.rulingNote)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(primaryText.opacity(0.92))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(warmGold.opacity(isDark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(warmGold.opacity(0.30), lineWidth: 0.8)
                        )

                    ForEach(QuranSajdahCatalog.allSupplications) { sup in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(sup.label.uppercased())
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(warmGold)

                            Text(sup.arabic)
                                .font(.system(size: 20, weight: .medium, design: .serif))
                                .foregroundStyle(primaryText)
                                .multilineTextAlignment(.trailing)
                                .lineSpacing(8)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .environment(\.layoutDirection, .rightToLeft)

                            Text(sup.transliteration)
                                .font(.caption.italic())
                                .foregroundStyle(warmGold.opacity(isDark ? 0.92 : 0.85))

                            Text(sup.translation)
                                .font(.caption)
                                .foregroundStyle(primaryText.opacity(isDark ? 0.80 : 0.72))
                                .lineSpacing(2.5)

                            Text(sup.source)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(secondaryText)
                        }
                        .padding(.vertical, 4)

                        if sup.id != QuranSajdahCatalog.allSupplications.last?.id {
                            Divider()
                                .overlay(border)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(card)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isSajdahReferenceExpanded ? warmGold.opacity(0.45) : border, lineWidth: isSajdahReferenceExpanded ? 1.2 : 1)
        )
    }

    // MARK: - Helpers

    private func recommendedPeriod() -> AdhkarPeriod {
        switch prayerManager.currentActivePrayer {
        case .fajr, .sunrise, .dhuhr:
            return .morning
        case .asr, .maghrib, .isha:
            return .evening
        }
    }

    private func count(for item: DhikrItem) -> Int {
        countsByKey[item.id] ?? 0
    }

    private func increment(_ item: DhikrItem) {
        let current = count(for: item)
        guard current < item.targetCount else { return }
        let next = current + 1
        withAnimation(.snappy(duration: 0.2)) {
            countsByKey[item.id] = next
        }
        if next >= item.targetCount {
            mediumHaptic.impactOccurred(intensity: 0.95)
            mediumHaptic.prepare()
        } else {
            lightHaptic.impactOccurred()
            lightHaptic.prepare()
        }
        saveCounts()
    }

    private func resetCurrentPeriod() {
        mediumHaptic.impactOccurred(intensity: 0.7)
        withAnimation(.snappy(duration: 0.22)) {
            for item in currentItems {
                countsByKey.removeValue(forKey: item.id)
            }
        }
        saveCounts()
    }

    private func loadCounts() {
        if let saved = UserDefaults.standard.dictionary(forKey: todayStorageKey) as? [String: Int] {
            countsByKey = saved
        } else {
            countsByKey = [:]
        }
    }

    private func saveCounts() {
        UserDefaults.standard.set(countsByKey, forKey: todayStorageKey)
    }
}

#if DEBUG
#Preview {
    AdhkarView()
        .environmentObject(PrayerManager())
        .environmentObject(ThemeManager())
}
#endif
