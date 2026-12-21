import SwiftUI

private enum QuranBrowseSegment: String, CaseIterable, Identifiable {
    case surahs = "Surahs"
    case juz = "Juz"
    case bookmarks = "Bookmarks"

    var id: String { rawValue }
}

private struct QuranReaderRoute: Hashable {
    let surahNumber: Int
    let startAyah: Int
    let scrollFraction: Double
}

struct QuranView: View {
    @EnvironmentObject private var quranManager: QuranManager
    @EnvironmentObject private var audioManager: QuranAudioManager
    @EnvironmentObject private var prayerManager: PrayerManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    @State private var activeSegment: QuranBrowseSegment = .surahs
    @State private var searchText: String = ""
    @State private var readerRoute: QuranReaderRoute?
    @State private var isShowingNowPlayingSheet: Bool = false
    @State private var isShowingDailyWirdSheet: Bool = false

    private let warmGold = Color(red: 0.831, green: 0.686, blue: 0.216) // #D4AF37

    private var filteredSurahs: [QuranSurah] {
        let q = Self.normalizedSearchText(searchText)
        guard !q.isEmpty else { return quranManager.surahs }
        return quranManager.surahs.filter {
            Self.normalizedSearchText($0.englishName).contains(q) ||
            Self.normalizedSearchText($0.englishTranslation).contains(q) ||
            Self.normalizedSearchText($0.arabicName).contains(q) ||
            String($0.number) == q
        }
    }

    /// Lightweight normalization folding diacritics/tashkeel and unifying Arabic letter variants
    /// (أ/إ/آ/ٱ → ا, ة → ه, ى → ي) so Arabic and English Surah queries match forgivingly.
    private static func normalizedSearchText(_ input: String) -> String {
        let folded = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)

        var output = String.UnicodeScalarView()
        output.reserveCapacity(folded.unicodeScalars.count)

        for scalar in folded.unicodeScalars {
            let v = scalar.value
            // Strip Arabic combining marks / tashkeel, tatweel (0640), superscript alef (0670), and Quranic annotation marks
            if (0x0610...0x061A).contains(v)
                || (0x064B...0x065F).contains(v)
                || v == 0x0640
                || v == 0x0670
                || (0x06D6...0x06ED).contains(v)
                || scalar.properties.generalCategory == .nonspacingMark {
                continue
            }

            switch scalar {
            case "أ", "إ", "آ", "ٱ":
                output.append("ا")
            case "ة":
                output.append("ه")
            case "ى":
                output.append("ي")
            default:
                output.append(scalar)
            }
        }

        return String(output)
    }

    var body: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        NavigationStack {
            ZStack(alignment: .bottom) {
                bg.ignoresSafeArea()

                if !quranManager.isLoaded {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(accent)
                        Text("Loading Holy Quran...")
                            .font(.subheadline)
                            .foregroundStyle(secondaryText)
                    }
                } else {
                    VStack(spacing: 14) {
                        // Top Header + Audio Player Button
                        HStack(alignment: .center, spacing: 8) {
                            Text("Quran")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            Spacer(minLength: 6)

                            HStack(spacing: 7) {
                                // Compact Interactive Daily Wird Capsule ([pages]/[goal] p • [streak]d)
                                Button {
                                    isShowingDailyWirdSheet = true
                                } label: {
                                    HStack(spacing: 5) {
                                        ZStack {
                                            Circle()
                                                .stroke(warmGold.opacity(0.25), lineWidth: 2)
                                                .frame(width: 14, height: 14)

                                            Circle()
                                                .trim(from: 0, to: quranManager.dailyWirdFraction)
                                                .stroke(warmGold, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                                .frame(width: 14, height: 14)
                                                .rotationEffect(.degrees(-90))
                                        }

                                        Text("\(quranManager.pagesReadToday)/\(quranManager.dailyPageGoal) p • \(quranManager.readingStreakDays)d")
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(primaryText)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.85)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .background(card, in: Capsule())
                                    .overlay(Capsule().stroke(warmGold.opacity(0.35), lineWidth: 1))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    isShowingNowPlayingSheet = true
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: audioManager.isPlaying ? "waveform" : "headphones")
                                            .font(.caption.weight(.bold))
                                        Text("Listen")
                                            .font(.caption.weight(.bold))
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    .foregroundStyle(audioManager.isPlaying ? .black : primaryText)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7.5)
                                    .background(
                                        audioManager.isPlaying ? accent : card,
                                        in: Capsule()
                                    )
                                    .overlay(Capsule().stroke(border, lineWidth: 1))
                                    .fixedSize(horizontal: true, vertical: false)
                                }
                                .buttonStyle(.plain)
                            }
                            .layoutPriority(1)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)

                        // Continue Reading & Listen Resume Card
                        continueReadingCard(
                            card: card,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            border: border,
                            accent: accent
                        )
                        .padding(.horizontal, 20)

                        // Segment Switcher: Surahs | Juz | Bookmarks
                        HStack(spacing: 6) {
                            ForEach(QuranBrowseSegment.allCases) { segment in
                                let isSelected = activeSegment == segment
                                Button {
                                    withAnimation(.snappy(duration: 0.22)) {
                                        activeSegment = segment
                                    }
                                } label: {
                                    Text(segment.rawValue)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(isSelected ? .black : primaryText.opacity(0.8))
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

                        // Search Bar (Surahs tab)
                        if activeSegment == .surahs {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(secondaryText)
                                TextField("Search 114 surahs by name or number...", text: $searchText)
                                    .font(.subheadline)
                                    .foregroundStyle(primaryText)
                                if !searchText.isEmpty {
                                    Button {
                                        searchText = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(secondaryText)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(border, lineWidth: 1)
                            )
                            .padding(.horizontal, 20)
                        }

                        // List Content
                        ScrollView(showsIndicators: false) {
                            LazyVStack(spacing: 8) {
                                switch activeSegment {
                                case .surahs:
                                    surahListHeader(primaryText: primaryText, secondaryText: secondaryText)

                                    ForEach(filteredSurahs) { surah in
                                        surahRow(
                                            surah: surah,
                                            card: card,
                                            primaryText: primaryText,
                                            secondaryText: secondaryText,
                                            border: border,
                                            accent: accent
                                        )
                                    }

                                case .juz:
                                    ForEach(quranManager.juzEntries) { entry in
                                        juzRow(
                                            entry: entry,
                                            card: card,
                                            primaryText: primaryText,
                                            secondaryText: secondaryText,
                                            border: border,
                                            accent: accent
                                        )
                                    }

                                case .bookmarks:
                                    bookmarksList(
                                        card: card,
                                        primaryText: primaryText,
                                        secondaryText: secondaryText,
                                        border: border,
                                        accent: accent
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, audioManager.currentSurahNumber != nil ? 96 : 24)
                        }
                    }
                }

                // Floating Mini-Player Bar
                if audioManager.currentSurahNumber != nil {
                    QuranMiniPlayerBar {
                        isShowingNowPlayingSheet = true
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(item: $readerRoute) { route in
                QuranReaderView(
                    surahNumber: route.surahNumber,
                    startAyah: route.startAyah,
                    initialScrollFraction: route.scrollFraction
                )
            }
        }
        .sheet(isPresented: $isShowingNowPlayingSheet) {
            QuranNowPlayingSheet()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingDailyWirdSheet) {
            DailyWirdSheet()
                .presentationDetents([.fraction(0.64), .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: quranManager.isLoaded) { _, loaded in
            if loaded {
                audioManager.registerSurahs(quranManager.surahs)
            }
        }
        .onAppear {
            if quranManager.isLoaded {
                audioManager.registerSurahs(quranManager.surahs)
            }
            audioManager.refreshDownloadedIndex()
            consumePendingSurahJump()
        }
        .onChange(of: quranManager.pendingSurahToOpen) { _, _ in
            consumePendingSurahJump()
        }
    }

    private func consumePendingSurahJump() {
        guard let target = quranManager.pendingSurahToOpen else { return }
        quranManager.pendingSurahToOpen = nil
        activeSegment = .surahs
        readerRoute = QuranReaderRoute(surahNumber: target, startAyah: 1, scrollFraction: 0)
    }

    // MARK: - Continue Reading Hero Card

    private func continueReadingCard(
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let last = quranManager.lastRead
        let lastSurah = quranManager.surah(number: last.surahNumber)
        let lastAyah = quranManager.ayah(surahNumber: last.surahNumber, ayahNumber: last.ayahNumber)
        let khatmahJuz = quranManager.khatmahJuzCompleted
        let khatmahPercent = quranManager.khatmahPercent
        let khatmahFraction = quranManager.khatmahFraction

        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "book.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(accent)
                        Text("LAST READ")
                            .font(.system(size: 10, weight: .heavy))
                            .tracking(1.0)
                            .foregroundStyle(accent)
                    }

                    Text(lastSurah?.englishName ?? "Al-Faatiha")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(primaryText)

                    Text("Ayah \(last.ayahNumber) • Juz \(lastAyah?.juz ?? 1) • Page \(lastAyah?.page ?? 1)")
                        .font(.caption)
                        .foregroundStyle(secondaryText)

                    Text("\(khatmahJuz) / 30 Juz • \(khatmahPercent)% Khatmah")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(warmGold)
                        .padding(.top, 1)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        let isPlayingLast = audioManager.currentSurahNumber == last.surahNumber && audioManager.isPlaying
                        if isPlayingLast {
                            audioManager.pause()
                        } else {
                            let startAyah = (audioManager.currentSurahNumber == last.surahNumber && audioManager.currentTime > 0)
                                ? (audioManager.currentPlayingAyah ?? last.ayahNumber)
                                : last.ayahNumber
                            audioManager.play(
                                surahNumber: last.surahNumber,
                                startAyah: startAyah,
                                englishName: lastSurah?.englishName,
                                arabicName: lastSurah?.arabicName
                            )
                            readerRoute = QuranReaderRoute(
                                surahNumber: last.surahNumber,
                                startAyah: startAyah,
                                scrollFraction: 0
                            )
                        }
                    } label: {
                        Image(systemName: (audioManager.currentSurahNumber == last.surahNumber && audioManager.isPlaying) ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(primaryText)
                            .frame(width: 38, height: 38)
                            .background(primaryText.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        let resumeAyah = (audioManager.currentSurahNumber == last.surahNumber && (audioManager.isPlaying || audioManager.currentTime > 0))
                            ? (audioManager.currentPlayingAyah ?? last.ayahNumber)
                            : last.ayahNumber
                        readerRoute = QuranReaderRoute(
                            surahNumber: last.surahNumber,
                            startAyah: resumeAyah,
                            scrollFraction: last.scrollFraction
                        )
                    } label: {
                        Text("Resume")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 15)
            .padding(.bottom, 12)

            // Thin 3pt warm-gold Khatmah progress bar along the bottom edge
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(primaryText.opacity(0.08))
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [warmGold.opacity(0.85), warmGold],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * khatmahFraction)
                }
            }
            .frame(height: 3)
        }
        .background(
            ZStack {
                card
                RadialGradient(
                    colors: [accent.opacity(0.16), .clear],
                    center: .topTrailing,
                    startRadius: 8,
                    endRadius: 200
                )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }

    // MARK: - Editorial Surah Header (geometric cartouche)

    private func surahListHeader(primaryText: Color, secondaryText: Color) -> some View {
        let playing = audioManager.currentSurahNumber.flatMap { quranManager.surah(number: $0) }
        let showFridayKahf = prayerManager.isFriday(Date()) && prayerManager.showAlKahfFridayShortcut

        return VStack(spacing: 6) {
            SurahCartoucheHeader(
                arabicTitle: playing?.arabicName ?? "القرآن الكريم",
                subtitle: playing.map { "NOW RECITING • \($0.englishName.uppercased())" } ?? "114 SURAHS",
                textColor: primaryText,
                secondaryColor: secondaryText
            )

            if showFridayKahf {
                Button {
                    readerRoute = QuranReaderRoute(surahNumber: 18, startAyah: 1, scrollFraction: 0)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("Al-Kahf →")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(warmGold)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 4)
                    .background(warmGold.opacity(0.14), in: Capsule())
                    .overlay(Capsule().stroke(warmGold.opacity(0.42), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    // MARK: - Surah List Row

    private func surahRow(
        surah: QuranSurah,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let isPlayingThis = audioManager.currentSurahNumber == surah.number && audioManager.isPlaying
        let isActiveAudioSurah = audioManager.currentSurahNumber == surah.number && (audioManager.isPlaying || audioManager.currentTime > 0)
        let isDownloaded = audioManager.downloadedSurahs.contains(surah.number)
        let dlProgress = audioManager.downloadProgress(for: surah.number)

        return HStack(spacing: 12) {
            Button {
                // If this surah is currently reciting (or paused mid-surah), open directly at the active playing ayah!
                let targetAyah = isActiveAudioSurah ? max(1, audioManager.currentPlayingAyah ?? 1) : 1
                readerRoute = QuranReaderRoute(surahNumber: surah.number, startAyah: targetAyah, scrollFraction: 0)
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(accent.opacity(0.13))
                            .frame(width: 38, height: 38)
                        Text("\(surah.number)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(surah.englishName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(primaryText)
                        Text("\(surah.revelationType) • \(surah.ayahCount) Ayahs")
                            .font(.caption2)
                            .foregroundStyle(secondaryText)
                    }

                    Spacer()

                    Text(surah.arabicName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(primaryText.opacity(0.9))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Play / Pause Audio — tapping Play opens the Surah directly with live ayah highlight & auto-scroll!
            Button {
                if isPlayingThis {
                    audioManager.pause()
                } else {
                    let targetAyah = isActiveAudioSurah ? max(1, audioManager.currentPlayingAyah ?? 1) : 1
                    audioManager.play(
                        surahNumber: surah.number,
                        startAyah: targetAyah,
                        englishName: surah.englishName,
                        arabicName: surah.arabicName
                    )
                    readerRoute = QuranReaderRoute(surahNumber: surah.number, startAyah: targetAyah, scrollFraction: 0)
                }
            } label: {
                Image(systemName: isPlayingThis ? "pause.circle.fill" : "play.circle")
                    .font(.system(size: 23))
                    .foregroundStyle(isPlayingThis ? accent : secondaryText)
            }
            .buttonStyle(.plain)

            // Offline Download Status & Live Progress Indicator (Matches Offline Downloads screen!)
            if isDownloaded {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 19))
                    .foregroundStyle(Color(red: 0.22, green: 0.80, blue: 0.50))
                    .frame(width: 30, height: 30)
                    .accessibilityLabel("Downloaded for offline playback")
            } else if let progress = dlProgress {
                Button {
                    audioManager.cancelDownload(surahNumber: surah.number)
                } label: {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.7)
                            .tint(accent)
                        Text("\(Int(progress * 100))%")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(accent)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(accent.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            } else if audioManager.isQueuedForDownload(surahNumber: surah.number) {
                Button {
                    audioManager.cancelDownload(surahNumber: surah.number)
                } label: {
                    Text("Queued")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(secondaryText)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(primaryText.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    audioManager.downloadSurah(surah.number)
                } label: {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(secondaryText.opacity(0.8))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .activeVerseSpotlight(isPlayingThis)
        .background(card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isPlayingThis ? accent.opacity(0.45) : border, lineWidth: 1)
        )
    }

    // MARK: - Juz Row

    private func juzRow(
        entry: QuranJuzEntry,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        Button {
            readerRoute = QuranReaderRoute(
                surahNumber: entry.startSurahNumber,
                startAyah: entry.startAyahNumber,
                scrollFraction: 0
            )
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(accent.opacity(0.14))
                        .frame(width: 40, height: 40)
                    Text("\(entry.juzNumber)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Juz \(entry.juzNumber)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(primaryText)
                    Text("Starts at \(entry.startSurahEnglish) \(entry.startSurahNumber):\(entry.startAyahNumber) • Page \(entry.startPage)")
                        .font(.caption2)
                        .foregroundStyle(secondaryText)
                }

                Spacer()

                Text(QuranTextHelper.juzArabicTitle(for: entry.juzNumber))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(primaryText.opacity(0.9))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bookmarks List

    @ViewBuilder
    private func bookmarksList(
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        if quranManager.bookmarks.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "bookmark.slash")
                    .font(.title2)
                    .foregroundStyle(secondaryText)
                Text("No saved bookmarks yet")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(primaryText)
                Text("Long-press any Ayah in the reader to bookmark it here. Your Last Read spot is always saved automatically.")
                    .font(.caption)
                    .foregroundStyle(secondaryText)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(28)
            .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(border, lineWidth: 1))
        } else {
            ForEach(quranManager.bookmarks) { bm in
                let bmSurah = quranManager.surah(number: bm.surahNumber)
                HStack(spacing: 12) {
                    Button {
                        readerRoute = QuranReaderRoute(
                            surahNumber: bm.surahNumber,
                            startAyah: bm.ayahNumber,
                            scrollFraction: 0
                        )
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "bookmark.fill")
                                .font(.subheadline)
                                .foregroundStyle(accent)
                                .frame(width: 32, height: 32)
                                .background(accent.opacity(0.14), in: Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(bm.surahNumber). \(bmSurah?.englishName ?? "Surah \(bm.surahNumber)") • Ayah \(bm.ayahNumber)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                if !bm.label.isEmpty {
                                    Text(bm.label)
                                        .font(.caption)
                                        .foregroundStyle(accent)
                                }
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        quranManager.removeBookmark(id: bm.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(secondaryText)
                            .padding(8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(border, lineWidth: 1))
            }
        }
    }
}
