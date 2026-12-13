import SwiftUI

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

                        Divider()
                            .overlay(border)

                        Toggle(isOn: $audioManager.autoAdvanceNextSurah) {
                            HStack(spacing: 8) {
                                Image(systemName: "text.line.last.and.arrowtriangle.forward")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Auto-Advance Next Surah")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                    Text("Continue to the next Surah when playback ends")
                                        .font(.caption2)
                                        .foregroundStyle(secondaryText)
                                }
                            }
                        }
                        .tint(accent)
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
