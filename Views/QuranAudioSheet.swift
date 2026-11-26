import SwiftUI

// MARK: - Persistent Mini-Player Bar

struct QuranMiniPlayerBar: View {
    @EnvironmentObject private var audioManager: QuranAudioManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    let onExpand: () -> Void

    var body: some View {
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        if let surahNum = audioManager.currentSurahNumber {
            let progress = audioManager.duration > 0 ? min(1.0, audioManager.currentTime / audioManager.duration) : 0

            VStack(spacing: 0) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(primaryText.opacity(0.08))
                        Rectangle()
                            .fill(accent)
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 2.5)

                HStack(spacing: 12) {
                    Button(action: onExpand) {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(accent.opacity(0.18))
                                    .frame(width: 38, height: 38)
                                if audioManager.isBuffering {
                                    ProgressView()
                                        .tint(accent)
                                        .scaleEffect(0.8)
                                } else {
                                    Image(systemName: "waveform")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(accent)
                                }
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(surahNum). \(audioManager.currentSurahTitle)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                    .lineLimit(1)

                                Text(audioManager.selectedReciter.displayName)
                                    .font(.caption2)
                                    .foregroundStyle(secondaryText)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        audioManager.togglePlayPause()
                    } label: {
                        Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 34, height: 34)
                            .background(accent, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        audioManager.stop()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(secondaryText)
                            .frame(width: 28, height: 28)
                            .background(primaryText.opacity(0.07), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
        }
    }
}

// MARK: - Expanded Now Playing & Reciter Picker Sheet

struct QuranNowPlayingSheet: View {
    @EnvironmentObject private var audioManager: QuranAudioManager
    @EnvironmentObject private var quranManager: QuranManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.dismiss) private var dismiss

    @State private var isDraggingSlider = false
    @State private var dragValue: TimeInterval = 0

    var body: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        let activeSurah = audioManager.currentSurahNumber ?? quranManager.lastRead.surahNumber
        let surahMeta = quranManager.surah(number: activeSurah)
        let isOffline = audioManager.isDownloaded(surahNumber: activeSurah)
        let dlProgress = audioManager.downloadProgress(for: activeSurah)

        ZStack {
            bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    // Header
                    HStack {
                        Text("Quran Audio")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(primaryText)
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(secondaryText)
                                .frame(width: 32, height: 32)
                                .background(card, in: Circle())
                        }
                    }

                    // Surah Artwork Card
                    VStack(spacing: 10) {
                        Text(surahMeta?.arabicName ?? audioManager.currentSurahArabic)
                            .font(quranManager.scriptStyle.swiftUIFont(size: 36))
                            .foregroundStyle(primaryText)
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)

                        Text("\(activeSurah). \(surahMeta?.englishName ?? audioManager.currentSurahTitle)")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(primaryText)

                        Text(audioManager.selectedReciter.displayName)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(accent)

                        // Offline badge / download button
                        HStack(spacing: 8) {
                            if isOffline {
                                Label("Downloaded Offline", systemImage: "checkmark.circle.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(accent.opacity(0.14), in: Capsule())

                                Button {
                                    audioManager.deleteDownloadedSurah(activeSurah)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(secondaryText)
                                        .padding(7)
                                        .background(primaryText.opacity(0.07), in: Circle())
                                }
                            } else if let progress = dlProgress {
                                HStack(spacing: 6) {
                                    ProgressView()
                                        .scaleEffect(0.75)
                                        .tint(accent)
                                    Text("Downloading \(Int(progress * 100))%")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(primaryText.opacity(0.08), in: Capsule())
                            } else {
                                Button {
                                    audioManager.downloadSurah(activeSurah)
                                } label: {
                                    Label("Download Offline", systemImage: "arrow.down.circle.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(primaryText.opacity(0.08), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .padding(.horizontal, 16)
                    .background(
                        ZStack {
                            card
                            RadialGradient(
                                colors: [accent.opacity(0.18), .clear],
                                center: .top,
                                startRadius: 10,
                                endRadius: 220
                            )
                        }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                    // Playback Scrubber & Transport Controls
                    VStack(spacing: 14) {
                        Slider(
                            value: Binding(
                                get: { isDraggingSlider ? dragValue : audioManager.currentTime },
                                set: { newVal in
                                    isDraggingSlider = true
                                    dragValue = newVal
                                }
                            ),
                            in: 0...max(audioManager.duration, 1),
                            onEditingChanged: { editing in
                                if !editing {
                                    audioManager.seek(to: dragValue)
                                    isDraggingSlider = false
                                }
                            }
                        )
                        .tint(accent)

                        HStack {
                            Text(QuranAudioManager.formatTime(isDraggingSlider ? dragValue : audioManager.currentTime))
                            Spacer()
                            Text(QuranAudioManager.formatTime(audioManager.duration))
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(secondaryText)

                        if let err = audioManager.playbackError {
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .multilineTextAlignment(.center)
                        }

                        HStack(spacing: 24) {
                            Button { audioManager.playPreviousSurah() } label: {
                                Image(systemName: "backward.end.fill")
                                    .font(.title3)
                                    .foregroundStyle(primaryText)
                            }

                            Button { audioManager.skipBackward(seconds: 15) } label: {
                                Image(systemName: "gobackward.15")
                                    .font(.title2)
                                    .foregroundStyle(primaryText)
                            }

                            Button {
                                if audioManager.currentSurahNumber == nil {
                                    audioManager.play(
                                        surahNumber: activeSurah,
                                        englishName: surahMeta?.englishName,
                                        arabicName: surahMeta?.arabicName
                                    )
                                } else {
                                    audioManager.togglePlayPause()
                                }
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(accent)
                                        .frame(width: 64, height: 64)
                                    if audioManager.isBuffering {
                                        ProgressView()
                                            .tint(.black)
                                    } else {
                                        Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                                            .font(.title2.weight(.bold))
                                            .foregroundStyle(.black)
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            Button { audioManager.skipForward(seconds: 15) } label: {
                                Image(systemName: "goforward.15")
                                    .font(.title2)
                                    .foregroundStyle(primaryText)
                            }

                            Button { audioManager.playNextSurah() } label: {
                                Image(systemName: "forward.end.fill")
                                    .font(.title3)
                                    .foregroundStyle(primaryText)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .padding(18)
                    .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                    // Curated 5-Reciter Picker
                    VStack(alignment: .leading, spacing: 10) {
                        Text("RECITER")
                            .font(.caption.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(secondaryText)
                            .padding(.leading, 4)

                        VStack(spacing: 6) {
                            ForEach(QuranReciter.allCases) { reciter in
                                let isSelected = audioManager.selectedReciter == reciter
                                Button {
                                    audioManager.switchReciter(reciter)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(reciter.displayName)
                                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                                .foregroundStyle(primaryText)
                                            Text(reciter.originSubtitle)
                                                .font(.caption2)
                                                .foregroundStyle(secondaryText)
                                        }
                                        Spacer()
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isSelected ? accent : secondaryText.opacity(0.35))
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        isSelected ? accent.opacity(0.12) : .clear,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                        .background(card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(border, lineWidth: 1)
                        )
                    }
                }
                .padding(20)
            }
        }
    }
}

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

// MARK: - Offline Audio Downloads Manager View (Used in Settings & Reader)

struct QuranOfflineDownloadsView: View {
    @EnvironmentObject private var quranManager: QuranManager
    @EnvironmentObject private var audioManager: QuranAudioManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    @State private var searchText: String = ""
    @State private var isConfirmingClearAll: Bool = false

    private var filteredSurahs: [QuranSurah] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return quranManager.surahs }
        return quranManager.surahs.filter {
            $0.englishName.lowercased().contains(q) ||
            $0.arabicName.contains(q) ||
            String($0.number) == q
        }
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

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    // Storage Summary Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(audioManager.selectedReciter.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Text("\(audioManager.downloadedSurahs.count) / 114 surahs downloaded • \(QuranAudioManager.formatBytes(audioManager.totalDownloadedBytes)) total")
                                    .font(.caption)
                                    .foregroundStyle(secondaryText)
                            }
                            Spacer()
                            if audioManager.downloadedSurahs.count > 0 {
                                Button("Clear") {
                                    isConfirmingClearAll = true
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.red.opacity(0.12), in: Capsule())
                            }
                        }

                        // Batch Download Controls: Download All (114) + Juz Amma (78–114) + Cancel All
                        if audioManager.isDownloadingAny {
                            HStack(spacing: 10) {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(accent)
                                Text("Downloading (\(audioManager.downloadProgressByKey.count) active, \(audioManager.queuedDownloadKeys.count) queued)…")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(secondaryText)
                                Spacer()
                                Button("Stop All") {
                                    audioManager.cancelAllDownloads()
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.red.opacity(0.14), in: Capsule())
                            }
                            .padding(.top, 2)
                        } else if audioManager.downloadedSurahs.count < 114 {
                            VStack(spacing: 8) {
                                Button {
                                    audioManager.downloadAllSurahs()
                                } label: {
                                    Label("Download All (114 Surahs)", systemImage: "arrow.down.circle.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.black)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    audioManager.downloadBatch(Array(78...114))
                                } label: {
                                    Label("Download Juz Amma (Surahs 78–114)", systemImage: "arrow.down.circle")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(primaryText.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                    // Search Bar
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(secondaryText)
                        TextField("Filter surahs...", text: $searchText)
                            .foregroundStyle(primaryText)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                    // Per-Surah Download List
                    LazyVStack(spacing: 6) {
                        ForEach(filteredSurahs) { surah in
                            let downloaded = audioManager.downloadedSurahs.contains(surah.number)
                            let progress = audioManager.downloadProgress(for: surah.number)

                            HStack(spacing: 12) {
                                Text("\(surah.number)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(secondaryText)
                                    .frame(width: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(surah.englishName)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(primaryText)
                                    Text("\(surah.ayahCount) Ayahs")
                                        .font(.caption2)
                                        .foregroundStyle(secondaryText)
                                }

                                Spacer()

                                if downloaded {
                                    HStack(spacing: 10) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.subheadline)
                                            .foregroundStyle(Color(red: 0.22, green: 0.80, blue: 0.50))

                                        Button {
                                            audioManager.deleteDownloadedSurah(surah.number)
                                        } label: {
                                            Image(systemName: "trash.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(secondaryText)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                } else if let p = progress {
                                    Button {
                                        audioManager.cancelDownload(surahNumber: surah.number)
                                    } label: {
                                        HStack(spacing: 4) {
                                            ProgressView()
                                                .scaleEffect(0.75)
                                                .tint(accent)
                                            Text("\(Int(p * 100))%")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(accent)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                } else if audioManager.isQueuedForDownload(surahNumber: surah.number) {
                                    Button {
                                        audioManager.cancelDownload(surahNumber: surah.number)
                                    } label: {
                                        Text("Queued")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(secondaryText)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(primaryText.opacity(0.08), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Button {
                                        audioManager.downloadSurah(surah.number)
                                    } label: {
                                        Image(systemName: "arrow.down.circle")
                                            .font(.title3)
                                            .foregroundStyle(accent)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("Offline Downloads")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete All Downloads?", isPresented: $isConfirmingClearAll) {
            Button("Cancel", role: .cancel) {}
            Button("Delete All", role: .destructive) {
                audioManager.cancelAllDownloads()
                audioManager.deleteAllDownloads(for: audioManager.selectedReciter)
            }
        } message: {
            Text("This will delete all \(audioManager.downloadedSurahs.count) downloaded surahs for \(audioManager.selectedReciter.displayName) (\(QuranAudioManager.formatBytes(audioManager.downloadedBytes(for: audioManager.selectedReciter)))). You can re-download them anytime.")
        }
    }
}
