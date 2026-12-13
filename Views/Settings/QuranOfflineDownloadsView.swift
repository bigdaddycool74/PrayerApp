import SwiftUI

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
                                Text("\(audioManager.downloadedSurahs.count) / 114 surahs downloaded â€¢ \(QuranAudioManager.formatBytes(audioManager.totalDownloadedBytes)) total")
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

                        // Batch Download Controls: Download All (114) + Juz Amma (78â€“114) + Cancel All
                        if audioManager.isDownloadingAny {
                            HStack(spacing: 10) {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(accent)
                                Text("Downloading (\(audioManager.downloadProgressByKey.count) active, \(audioManager.queuedDownloadKeys.count) queued)â€¦")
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
                                    Label("Download Juz Amma (Surahs 78â€“114)", systemImage: "arrow.down.circle")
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
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 124)
            }
            .contentMargins(.bottom, 36, for: .scrollContent)
            .clipped()
        }
        .navigationTitle("Offline Downloads")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(bg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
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
