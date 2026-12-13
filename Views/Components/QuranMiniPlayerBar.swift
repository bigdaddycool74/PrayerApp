import SwiftUI

// MARK: - Persistent Mini-Player Bar

struct QuranMiniPlayerBar: View {
    @EnvironmentObject private var audioManager: QuranAudioManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme

    let onExpand: () -> Void

    var body: some View {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = isDark ? themeManager.subtleBorderColor(systemScheme: systemScheme) : Color.black.opacity(0.12)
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
            .activeVerseSpotlight(audioManager.isPlaying, cornerRadius: 18)
            .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(isDark ? 0.28 : 0.12), radius: 14, y: 6)
        }
    }
}
