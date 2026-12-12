import SwiftUI
import UIKit
import AVKit

// MARK: - Isolated Top Live Prayer Strip (Prevents 15s Timer From Re-rendering QuranReaderView)

private struct ReaderPrayerStatusStrip: View {
    @EnvironmentObject private var prayerManager: PrayerManager
    let isDark: Bool
    let accent: Color

    var body: some View {
        HStack {
            Text("\(prayerManager.currentActivePrayer.rawValue) ends \(prayerManager.countdownText)")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(isDark ? .white.opacity(0.82) : .black.opacity(0.75))

            Spacer()

            Text("\(prayerManager.nextUpcomingPrayer.rawValue) at \(prayerManager.formattedTime(prayerManager.nextPrayerTimestamp))")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(isDark ? Color(white: 0.10) : Color(white: 0.92))
    }
}

// MARK: - Right-Margin Juz / Hizb / Sajda Indicator Model

struct MushafMarginMarker: Equatable {
    let charLocation: Int
    let topLine: String
    let bottomLine: String?
    let isJuzStart: Bool
    let isSajda: Bool
}

// MARK: - Custom UITextView With Live Audio Highlight Band, Viewport Line Separators & Right-Margin Juz/Hizb Labels

final class MushafLineTextView: UITextView {
    var showsLineSeparators: Bool = true {
        didSet {
            if oldValue != showsLineSeparators {
                setNeedsDisplay()
            }
        }
    }

    var separatorColor: UIColor = UIColor.white.withAlphaComponent(0.14) {
        didSet {
            setNeedsDisplay()
        }
    }

    var highlightedRange: NSRange? {
        didSet {
            if oldValue != highlightedRange {
                setNeedsDisplay()
            }
        }
    }

    var highlightFillColor: UIColor = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 0.10)
    /// Glowing 3pt vertical gold bar drawn along the leading (right, RTL) edge of the active verse.
    var highlightBarColor: UIColor = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1)
    var showsMarginInfo: Bool = true
    var marginMarkers: [MushafMarginMarker] = []
    var marginAccentColor: UIColor = .white
    var marginMutedColor: UIColor = UIColor.white.withAlphaComponent(0.62)

    override func draw(_ rect: CGRect) {
        let insetTop = textContainerInset.top
        let insetLeft = textContainerInset.left

        // 1. Draw soft QuranMajeed-style highlight band BEHIND the currently playing ayah (zero text rebuild!)
        if let range = highlightedRange,
           range.length > 0,
           range.location + range.length <= textStorage.length,
           let ctx = UIGraphicsGetCurrentContext() {
            let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            if glyphRange.length > 0 {
                ctx.saveGState()
                ctx.setFillColor(highlightFillColor.cgColor)
                let minXLimit: CGFloat = 6
                let maxXLimit: CGFloat = bounds.width - (showsMarginInfo ? 60 : 6)
                var spotlightUnion = CGRect.null

                layoutManager.enumerateEnclosingRects(
                    forGlyphRange: glyphRange,
                    withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                    in: textContainer
                ) { enclosingRect, _ in
                    var drawRect = enclosingRect.offsetBy(dx: insetLeft, dy: insetTop)
                    drawRect = drawRect.insetBy(dx: -5, dy: -5)
                    let clampedMinX = max(minXLimit, drawRect.minX)
                    let clampedMaxX = min(maxXLimit, drawRect.maxX)
                    if clampedMaxX > clampedMinX {
                        let finalRect = CGRect(
                            x: clampedMinX,
                            y: drawRect.minY,
                            width: clampedMaxX - clampedMinX,
                            height: drawRect.height
                        )
                        let path = UIBezierPath(roundedRect: finalRect, cornerRadius: 6)
                        ctx.addPath(path.cgPath)
                        ctx.fillPath()
                        spotlightUnion = spotlightUnion.union(finalRect)
                    }
                }

                if !spotlightUnion.isNull {
                    let barRect = CGRect(
                        x: spotlightUnion.maxX - 3,
                        y: spotlightUnion.minY + 3,
                        width: 3,
                        height: max(6, spotlightUnion.height - 6)
                    )
                    ctx.setShadow(offset: .zero, blur: 7, color: highlightBarColor.withAlphaComponent(0.85).cgColor)
                    ctx.setFillColor(highlightBarColor.cgColor)
                    ctx.addPath(UIBezierPath(roundedRect: barRect, cornerRadius: 1.5).cgPath)
                    ctx.fillPath()
                }
                ctx.restoreGState()
            }
        }

        // 2. Draw crisp Arabic calligraphy & Tajweed colors ON TOP of the highlight band
        super.draw(rect)
        guard textStorage.length > 0 else { return }

        // 3. Draw viewport-only horizontal Mushaf line separators
        if showsLineSeparators, let ctx = UIGraphicsGetCurrentContext() {
            ctx.saveGState()
            ctx.setStrokeColor(separatorColor.cgColor)
            ctx.setLineWidth(0.75)

            // Enumerate ONLY the glyphs intersecting the visible draw rect (O(visible lines), not entire surah!)
            let containerRect = rect
                .offsetBy(dx: -insetLeft, dy: -insetTop)
                .insetBy(dx: 0, dy: -40)
            let visibleGlyphRange = layoutManager.glyphRange(forBoundingRect: containerRect, in: textContainer)
            let horizontalInset: CGFloat = 14

            if visibleGlyphRange.length > 0 {
                layoutManager.enumerateLineFragments(forGlyphRange: visibleGlyphRange) { lineRect, _, _, _, _ in
                    let y = lineRect.maxY + insetTop + 2
                    guard y >= rect.minY - 4 && y <= rect.maxY + 4 else { return }
                    ctx.move(to: CGPoint(x: horizontalInset, y: y))
                    ctx.addLine(to: CGPoint(x: self.bounds.width - horizontalInset, y: y))
                    ctx.strokePath()
                }
            }

            ctx.restoreGState()
        }

        // 4. Draw authentic QuranMajeed-style right-margin Juz / Hizb / Sajda indicators aligned to exact line
        if showsMarginInfo && !marginMarkers.isEmpty {
            let para = NSMutableParagraphStyle()
            para.alignment = .center
            para.baseWritingDirection = .rightToLeft
            para.lineBreakMode = .byTruncatingTail

            let marginWidth: CGFloat = 56
            let marginX = bounds.width - marginWidth - 3

            for marker in marginMarkers {
                guard marker.charLocation < textStorage.length else { continue }
                let glyphIdx = layoutManager.glyphIndexForCharacter(at: marker.charLocation)
                let lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIdx, effectiveRange: nil)
                guard !lineRect.isEmpty else { continue }

                let centerY = lineRect.midY + insetTop
                guard centerY >= rect.minY - 36 && centerY <= rect.maxY + 36 else { continue }

                let topFont: UIFont = marker.isJuzStart
                    ? UIFont.systemFont(ofSize: 11.5, weight: .bold)
                    : (marker.isSajda ? UIFont.systemFont(ofSize: 11.5, weight: .bold) : UIFont.systemFont(ofSize: 10.0, weight: .semibold))
                let sajdahGold = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1.0)
                let topColor: UIColor = marker.isSajda
                    ? sajdahGold
                    : (marker.isJuzStart ? marginAccentColor : marginMutedColor)

                let topAttrs: [NSAttributedString.Key: Any] = [
                    .font: topFont,
                    .foregroundColor: topColor,
                    .paragraphStyle: para
                ]

                if let bottomLine = marker.bottomLine {
                    let bottomFont = UIFont.systemFont(ofSize: 10.0, weight: .medium)
                    let bottomColor: UIColor = marker.isSajda ? sajdahGold : marginMutedColor
                    let bottomAttrs: [NSAttributedString.Key: Any] = [
                        .font: bottomFont,
                        .foregroundColor: bottomColor,
                        .paragraphStyle: para
                    ]
                    let topH: CGFloat = 15
                    let botH: CGFloat = 14
                    let totalH = topH + botH + 1
                    let startY = centerY - totalH / 2.0
                    (marker.topLine as NSString).draw(
                        in: CGRect(x: marginX, y: startY, width: marginWidth, height: topH),
                        withAttributes: topAttrs
                    )
                    (bottomLine as NSString).draw(
                        in: CGRect(x: marginX, y: startY + topH + 1, width: marginWidth, height: botH),
                        withAttributes: bottomAttrs
                    )
                } else {
                    let h: CGFloat = 16
                    (marker.topLine as NSString).draw(
                        in: CGRect(x: marginX, y: centerY - h / 2.0, width: marginWidth, height: h),
                        withAttributes: topAttrs
                    )
                }
            }
        }
    }
}

// MARK: - Mushaf Page Chunking & Per-Page LRU Render Cache (Zero-Lag Switching Across All 114 Surahs)

private struct QuranMushafPageChunk: Equatable {
    let pageNumber: Int
    let ayahs: [QuranAyah]
    let precedingJuz: Int
    let precedingHizbQuarter: Int

    var firstAyahNumber: Int { ayahs.first?.number ?? 1 }
    var lastAyahNumber: Int { ayahs.last?.number ?? 1 }

    static func chunks(
        for surah: QuranSurah,
        previousSurahLastJuz: Int,
        previousSurahLastHizbQuarter: Int
    ) -> [QuranMushafPageChunk] {
        var result: [QuranMushafPageChunk] = []
        var currentPage = -1
        var bucket: [QuranAyah] = []
        var chunkPrecedingJuz = previousSurahLastJuz
        var chunkPrecedingHizbQ = previousSurahLastHizbQuarter

        for ayah in surah.ayahs {
            if ayah.page != currentPage {
                if !bucket.isEmpty {
                    result.append(
                        QuranMushafPageChunk(
                            pageNumber: currentPage,
                            ayahs: bucket,
                            precedingJuz: chunkPrecedingJuz,
                            precedingHizbQuarter: chunkPrecedingHizbQ
                        )
                    )
                    if let last = bucket.last {
                        chunkPrecedingJuz = last.juz
                        chunkPrecedingHizbQ = last.hizbQuarter
                    }
                    bucket.removeAll(keepingCapacity: true)
                }
                currentPage = ayah.page
            }
            bucket.append(ayah)
        }
        if !bucket.isEmpty {
            result.append(
                QuranMushafPageChunk(
                    pageNumber: currentPage,
                    ayahs: bucket,
                    precedingJuz: chunkPrecedingJuz,
                    precedingHizbQuarter: chunkPrecedingHizbQ
                )
            )
        }
        return result
    }
}

private struct MushafPageRenderConfig: Equatable {
    let style: QuranScriptStyle
    let isTajweed: Bool
    let fontSize: Double
    let translationMode: QuranTranslationDisplayMode
    let translationFontSize: Double
    let showLineSeparators: Bool
    let showPageNumbers: Bool
    let showHizbInfo: Bool
    let isDark: Bool
    let accentRaw: String
    let accentUIColor: UIColor

    static func == (lhs: MushafPageRenderConfig, rhs: MushafPageRenderConfig) -> Bool {
        lhs.style == rhs.style
            && lhs.isTajweed == rhs.isTajweed
            && Int(lhs.fontSize) == Int(rhs.fontSize)
            && lhs.translationMode == rhs.translationMode
            && Int(lhs.translationFontSize) == Int(rhs.translationFontSize)
            && lhs.showLineSeparators == rhs.showLineSeparators
            && lhs.showPageNumbers == rhs.showPageNumbers
            && lhs.showHizbInfo == rhs.showHizbInfo
            && lhs.isDark == rhs.isDark
            && lhs.accentRaw == rhs.accentRaw
    }

    var styleKey: String {
        "\(style.rawValue)-\(isTajweed)-\(Int(fontSize))-\(translationMode.rawValue)-\(Int(translationFontSize))-\(showHizbInfo)-\(isDark)-\(accentRaw)"
    }
}

private struct CachedMushafPageContent {
    let attributed: NSAttributedString
    let offsets: [(ayah: Int, location: Int)]
    let ayahRanges: [Int: NSRange]
    let marginMarkers: [MushafMarginMarker]
    let sajdahPillRanges: [NSRange]
}

private final class MushafPageCache {
    static let shared = MushafPageCache()
    private let lock = NSLock()
    private var entries: [String: CachedMushafPageContent] = [:]
    private var order: [String] = []
    private let maxEntries = 120

    func get(_ key: String) -> CachedMushafPageContent? {
        lock.lock()
        defer { lock.unlock() }
        return entries[key]
    }

    func set(_ key: String, value: CachedMushafPageContent) {
        lock.lock()
        defer { lock.unlock() }
        if entries[key] == nil {
            order.append(key)
        }
        entries[key] = value
        while order.count > maxEntries {
            let oldest = order.removeFirst()
            entries.removeValue(forKey: oldest)
        }
    }

    /// Builds or retrieves a single Mushaf page (~6–10 ayahs, < 0.5ms even with Tajweed!).
    func pageContent(
        surahNumber: Int,
        chunk: QuranMushafPageChunk,
        config: MushafPageRenderConfig,
        screenScale: CGFloat
    ) -> CachedMushafPageContent {
        let key = "s\(surahNumber)-\(config.styleKey)-p\(chunk.pageNumber)-\(chunk.firstAyahNumber)"
        if let hit = get(key) {
            return hit
        }

        let result = NSMutableAttributedString()
        result.beginEditing()
        var offsets: [(ayah: Int, location: Int)] = []
        offsets.reserveCapacity(chunk.ayahs.count)
        var ayahRanges: [Int: NSRange] = [:]
        ayahRanges.reserveCapacity(chunk.ayahs.count)
        var marginMarkers: [MushafMarginMarker] = []
        var sajdahPillRanges: [NSRange] = []

        let arabicFont = config.style.uiFont(size: CGFloat(config.fontSize))
        let translationPt = CGFloat(max(12, min(28, config.translationFontSize)))
        let translationFont = UIFont.systemFont(ofSize: translationPt, weight: .regular)
        let translitFont = UIFont.italicSystemFont(ofSize: translationPt)
        let rosetteFont = UIFont.systemFont(ofSize: CGFloat(max(14, config.fontSize * 0.52)), weight: .regular)
        let baseColor: UIColor = config.isDark ? .white : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        let mutedColor: UIColor = config.isDark ? UIColor.white.withAlphaComponent(0.68) : UIColor.black.withAlphaComponent(0.62)
        let translitColor: UIColor = config.isDark
            ? config.accentUIColor.withAlphaComponent(0.90)
            : config.accentUIColor.withAlphaComponent(0.92)
        let circleStrokeColor: UIColor = config.isDark ? UIColor.white.withAlphaComponent(0.75) : UIColor.black.withAlphaComponent(0.60)

        let showsExtraText = config.translationMode.isEnabled
        let bodyPara = NSMutableParagraphStyle()
        bodyPara.alignment = .right
        bodyPara.baseWritingDirection = .rightToLeft
        bodyPara.lineSpacing = CGFloat(max(14, config.fontSize * 0.52))
        bodyPara.paragraphSpacing = showsExtraText ? 8 : 4

        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: arabicFont,
            .foregroundColor: baseColor,
            .paragraphStyle: bodyPara
        ]

        let translitPara = NSMutableParagraphStyle()
        translitPara.alignment = .left
        translitPara.baseWritingDirection = .leftToRight
        translitPara.lineSpacing = 3
        translitPara.paragraphSpacing = config.translationMode.showsTranslation ? 6 : 16

        let translitAttrs: [NSAttributedString.Key: Any] = [
            .font: translitFont,
            .foregroundColor: translitColor,
            .paragraphStyle: translitPara
        ]

        let transPara = NSMutableParagraphStyle()
        transPara.alignment = .left
        transPara.baseWritingDirection = .leftToRight
        transPara.lineSpacing = 4
        transPara.paragraphSpacing = 16

        let transAttrs: [NSAttributedString.Key: Any] = [
            .font: translationFont,
            .foregroundColor: mutedColor,
            .paragraphStyle: transPara
        ]

        let newlineAttr = NSAttributedString(string: "\n")
        var prevJuz = chunk.precedingJuz
        var prevHizbQ = chunk.precedingHizbQuarter

        for ayah in chunk.ayahs {
            let ayahStartLocation = result.length
            offsets.append((ayah: ayah.number, location: ayahStartLocation))

            let isJuzTransition = (ayah.juz != prevJuz)
            let isHizbQuarterTransition = (ayah.hizbQuarter != prevHizbQ)

            if config.showHizbInfo {
                if isJuzTransition || isHizbQuarterTransition {
                    let hizbNum = ((ayah.hizbQuarter - 1) / 4) + 1
                    let quarterIdx = (ayah.hizbQuarter - 1) % 4

                    // Clean ornamental star/rosette (✽) right before the Juz/Hizb start ayah (matches QuranMajeed!)
                    let rosetteAttrs: [NSAttributedString.Key: Any] = [
                        .font: rosetteFont,
                        .foregroundColor: isJuzTransition ? config.accentUIColor : baseColor.withAlphaComponent(0.85),
                        .baselineOffset: CGFloat(config.fontSize * 0.08),
                        .paragraphStyle: bodyPara
                    ]
                    result.append(NSAttributedString(string: "✽ ", attributes: rosetteAttrs))

                    let topLine: String
                    let bottomLine: String?
                    if isJuzTransition {
                        topLine = "الجزء \(QuranTextHelper.arabicNumerals(ayah.juz))"
                        bottomLine = "الحزب \(QuranTextHelper.arabicNumerals(hizbNum))"
                    } else if quarterIdx == 0 {
                        topLine = "الحزب \(QuranTextHelper.arabicNumerals(hizbNum))"
                        bottomLine = nil
                    } else {
                        topLine = quarterIdx == 1 ? "ربع" : (quarterIdx == 2 ? "نصف" : "٣/٤")
                        bottomLine = "الحزب \(QuranTextHelper.arabicNumerals(hizbNum))"
                    }

                    marginMarkers.append(
                        MushafMarginMarker(
                            charLocation: ayahStartLocation,
                            topLine: topLine,
                            bottomLine: bottomLine,
                            isJuzStart: isJuzTransition,
                            isSajda: false
                        )
                    )
                }
            }

            prevJuz = ayah.juz
            prevHizbQ = ayah.hizbQuarter

            if config.style.usesIndoPakText {
                let rawText = QuranTextHelper.cleanedAyahText(
                    ayah.indopakText,
                    surahNumber: surahNumber,
                    ayahNumber: ayah.number,
                    isTajweed: false,
                    scriptStyle: .indopak
                )
                result.append(NSAttributedString(string: rawText, attributes: bodyAttrs))
            } else if config.isTajweed {
                let rawText = QuranTextHelper.cleanedAyahText(
                    ayah.tajweedText,
                    surahNumber: surahNumber,
                    ayahNumber: ayah.number,
                    isTajweed: true,
                    scriptStyle: config.style
                )
                TajweedParser.appendParsed(
                    from: rawText,
                    font: arabicFont,
                    baseColor: baseColor,
                    isDark: config.isDark,
                    paragraphStyle: bodyPara,
                    to: result
                )
            } else if config.style == .mushaf {
                let rawTagged = QuranTextHelper.cleanedAyahText(
                    ayah.tajweedText,
                    surahNumber: surahNumber,
                    ayahNumber: ayah.number,
                    isTajweed: true,
                    scriptStyle: .mushaf
                )
                let plainMushaf = TajweedParser.plainText(from: rawTagged)
                result.append(NSAttributedString(string: plainMushaf, attributes: bodyAttrs))
            } else {
                let rawText = QuranTextHelper.cleanedAyahText(
                    ayah.uthmaniText,
                    surahNumber: surahNumber,
                    ayahNumber: ayah.number,
                    isTajweed: false,
                    scriptStyle: config.style
                )
                result.append(NSAttributedString(string: rawText, attributes: bodyAttrs))
            }

            let badgeStart = result.length
            let badge = QuranTextHelper.ayahCircleAttachment(
                ayahNumber: ayah.number,
                arabicFont: arabicFont,
                strokeColor: circleStrokeColor,
                textColor: baseColor,
                screenScale: screenScale
            )
            result.append(badge)
            result.addAttribute(.paragraphStyle, value: bodyPara, range: NSRange(location: badgeStart, length: badge.length))

            // Record exact UTF-16 range of this Arabic ayah (including its circle badge) for live audio & Tafsir highlighting!
            let ayahLength = max(0, result.length - ayahStartLocation)
            ayahRanges[ayah.number] = NSRange(location: ayahStartLocation, length: ayahLength)

            // Render interactive right-aligned gold Arabic Sajdah pill on its own compact line below the Arabic verse
            if QuranSajdahCatalog.isSajdah(surah: surahNumber, ayah: ayah.number) || ayah.isSajda {
                let pillPara = NSMutableParagraphStyle()
                pillPara.alignment = .right
                pillPara.baseWritingDirection = .rightToLeft
                pillPara.paragraphSpacingBefore = 4
                pillPara.paragraphSpacing = showsExtraText ? 6 : 8

                result.append(newlineAttr)
                let pillStart = result.length
                let pillAttachment = Self.makeSajdahPillAttachment(isDark: config.isDark, screenScale: screenScale)
                result.append(pillAttachment)
                let pillRange = NSRange(location: pillStart, length: pillAttachment.length)
                result.addAttribute(.paragraphStyle, value: pillPara, range: pillRange)
                sajdahPillRanges.append(pillRange)
                if !showsExtraText {
                    result.append(newlineAttr)
                }
            }

            if config.translationMode.showsTransliteration && !ayah.transliterationText.isEmpty {
                result.append(newlineAttr)
                let prefix = config.translationMode.showsTranslation ? "" : "\(ayah.number). "
                result.append(NSAttributedString(string: "\(prefix)\(ayah.transliterationText)\n", attributes: translitAttrs))
            }

            if config.translationMode.showsTranslation {
                if !(config.translationMode.showsTransliteration && !ayah.transliterationText.isEmpty) {
                    result.append(newlineAttr)
                }
                result.append(NSAttributedString(string: "\(ayah.number). \(ayah.englishText)\n", attributes: transAttrs))
            }
        }

        result.endEditing()
        let built = CachedMushafPageContent(
            attributed: result,
            offsets: offsets,
            ayahRanges: ayahRanges,
            marginMarkers: marginMarkers,
            sajdahPillRanges: sajdahPillRanges
        )
        set(key, value: built)
        return built
    }

    private static func makeSajdahPillAttachment(isDark: Bool, screenScale: CGFloat) -> NSAttributedString {
        let gold = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1.0)
        let textColor = isDark ? gold : UIColor(red: 0.62, green: 0.48, blue: 0.08, alpha: 1.0)
        let fillColor = gold.withAlphaComponent(isDark ? 0.16 : 0.13)
        let strokeColor = gold.withAlphaComponent(0.48)

        let text = "سجدة" as NSString
        let font = UIFont.systemFont(ofSize: 12.0, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        let textSize = text.size(withAttributes: attrs)
        let padX: CGFloat = 10
        let padY: CGFloat = 3.5
        let size = CGSize(width: ceil(textSize.width + padX * 2), height: ceil(textSize.height + padY * 2))

        let format = UIGraphicsImageRendererFormat()
        format.scale = max(2.0, screenScale)
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: rect.height / 2)
            fillColor.setFill()
            path.fill()
            strokeColor.setStroke()
            path.lineWidth = 0.85
            path.stroke()

            let drawPoint = CGPoint(
                x: (size.width - textSize.width) / 2,
                y: (size.height - textSize.height) / 2
            )
            text.draw(at: drawPoint, withAttributes: attrs)
        }

        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = CGRect(origin: CGPoint(x: 0, y: -3), size: size)
        return NSAttributedString(attachment: attachment)
    }
}

// MARK: - Virtualized Mushaf Table Cells (Header + Single-Page Flowing Text)

/// Symmetrical Islamic cartouche: pointed-end banner, double gold border linework and
/// eight-point star medallions at both ends (gold #D4AF37 @ 45%).
private final class MushafCartoucheBanner: UIView {
    private let outerLayer = CAShapeLayer()
    private let innerLayer = CAShapeLayer()
    private let starLayer = CAShapeLayer()

    private static let gold = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1)
    private let sideInset: CGFloat = 58

    var contentLabel: UILabel? {
        didSet {
            oldValue?.removeFromSuperview()
            guard let label = contentLabel else { return }
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            NSLayoutConstraint.activate([
                label.topAnchor.constraint(equalTo: topAnchor, constant: 8),
                label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
                label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: sideInset),
                label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -sideInset)
            ])
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        for layer in [outerLayer, innerLayer, starLayer] {
            layer.fillColor = UIColor.clear.cgColor
            self.layer.addSublayer(layer)
        }
        outerLayer.strokeColor = Self.gold.withAlphaComponent(0.45).cgColor
        outerLayer.fillColor = Self.gold.withAlphaComponent(0.05).cgColor
        outerLayer.lineWidth = 1.3
        innerLayer.strokeColor = Self.gold.withAlphaComponent(0.25).cgColor
        innerLayer.lineWidth = 0.7
        starLayer.strokeColor = Self.gold.withAlphaComponent(0.45).cgColor
        starLayer.fillColor = Self.gold.withAlphaComponent(0.14).cgColor
        starLayer.lineWidth = 0.9
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func cartouchePath(in rect: CGRect) -> UIBezierPath {
        let tip = min(rect.height / 2, 30)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX + tip, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - tip, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX - tip, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + tip, y: rect.maxY))
        p.close()
        return p
    }

    private static func starPath(center: CGPoint, radius: CGFloat) -> UIBezierPath {
        let p = UIBezierPath()
        for i in 0..<16 {
            let r = i % 2 == 0 ? radius : radius * 0.62
            let a = CGFloat(i) * .pi / 8 - .pi / 2
            let pt = CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.close()
        return p
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let rect = bounds.insetBy(dx: 1, dy: 1)
        outerLayer.path = Self.cartouchePath(in: rect).cgPath
        innerLayer.path = Self.cartouchePath(in: rect.insetBy(dx: 5, dy: 5)).cgPath

        let medallionX: CGFloat = 32
        let star = UIBezierPath()
        star.append(Self.starPath(center: CGPoint(x: medallionX, y: bounds.midY), radius: 11))
        star.append(Self.starPath(center: CGPoint(x: bounds.maxX - medallionX, y: bounds.midY), radius: 11))
        starLayer.path = star.cgPath
    }
}

private final class MushafSurahHeaderCell: UITableViewCell {
    static let reuseId = "MushafSurahHeaderCell"

    private let titleLabel = UILabel()
    private let titleBanner = MushafCartoucheBanner()
    private let bismillahLabel = UILabel()
    private let bottomRule = UIView()
    private let stack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none

        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 1
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.5

        bismillahLabel.textAlignment = .center
        bismillahLabel.numberOfLines = 0

        bottomRule.translatesAutoresizingMaskIntoConstraints = false

        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        // Surah title sits inside an ornamental gold cartouche banner
        titleBanner.contentLabel = titleLabel
        stack.addArrangedSubview(titleBanner)
        stack.addArrangedSubview(bismillahLabel)

        contentView.addSubview(stack)
        contentView.addSubview(bottomRule)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            bottomRule.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            bottomRule.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            bottomRule.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            bottomRule.heightAnchor.constraint(equalToConstant: 0.75)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(surah: QuranSurah, config: MushafPageRenderConfig) {
        let baseColor: UIColor = config.isDark ? .white : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        // Larger, bold Surah title banner matching QuranMajeed's thick calligraphy strokes
        // (negative strokeWidth draws both fill + crisp outer stroke on single-weight Arabic .ttf fonts!)
        let titlePointSize = max(46.0, CGFloat(config.fontSize + 18))
        let titleFont = config.style.uiFont(size: titlePointSize)
        let titlePara = NSMutableParagraphStyle()
        titlePara.alignment = .center
        titlePara.baseWritingDirection = .rightToLeft
        titleLabel.attributedText = NSAttributedString(
            string: surah.arabicName,
            attributes: [
                .font: titleFont,
                .foregroundColor: baseColor,
                .strokeColor: baseColor,
                .strokeWidth: -3.2,
                .paragraphStyle: titlePara
            ]
        )

        titleBanner.setNeedsLayout()

        bottomRule.isHidden = !config.showLineSeparators
        bottomRule.backgroundColor = config.isDark
            ? UIColor.white.withAlphaComponent(0.16)
            : UIColor.black.withAlphaComponent(0.14)

        if surah.showsBismillahHeader {
            bismillahLabel.isHidden = false
            bismillahLabel.font = config.style.uiFont(size: CGFloat(config.fontSize))
            bismillahLabel.textColor = config.accentUIColor
            bismillahLabel.text = config.style.usesIndoPakText
                ? "بِسۡمِ اللهِ الرَّحۡمٰنِ الرَّحِيۡمِ"
                : "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ"
        } else {
            bismillahLabel.isHidden = true
            bismillahLabel.text = nil
        }
    }
}

private final class MushafPageTableCell: UITableViewCell {
    static let reuseId = "MushafPageTableCell"

    let textView = MushafLineTextView(usingTextLayoutManager: false)
    var surahNumber: Int = 1
    var ayahOffsets: [(ayah: Int, location: Int)] = []
    var ayahRanges: [Int: NSRange] = [:]
    var sajdahPillRanges: [NSRange] = []

    // Sleek QuranMajeed-style ornamental page divider shown at the bottom of each Mushaf page (Screen 1)
    private let pageFooterContainer = UIView()
    private let leftRule = UIView()
    private let rightRule = UIView()
    private let pagePillLabel = UILabel()
    private let verticalStack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none

        textView.isEditable = false
        textView.isSelectable = false
        textView.isScrollEnabled = false
        textView.scrollsToTop = false
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: 2, left: 16, bottom: 2, right: 16)
        textView.textContainer.lineFragmentPadding = 0

        // Ornamental Page Number Divider Footer
        pageFooterContainer.backgroundColor = .clear
        leftRule.translatesAutoresizingMaskIntoConstraints = false
        rightRule.translatesAutoresizingMaskIntoConstraints = false
        pagePillLabel.translatesAutoresizingMaskIntoConstraints = false
        pagePillLabel.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        pagePillLabel.textAlignment = .center
        pagePillLabel.layer.cornerRadius = 11
        pagePillLabel.layer.borderWidth = 0.8
        pagePillLabel.clipsToBounds = true

        pageFooterContainer.addSubview(leftRule)
        pageFooterContainer.addSubview(rightRule)
        pageFooterContainer.addSubview(pagePillLabel)

        NSLayoutConstraint.activate([
            pageFooterContainer.heightAnchor.constraint(equalToConstant: 36),
            pagePillLabel.centerXAnchor.constraint(equalTo: pageFooterContainer.centerXAnchor),
            pagePillLabel.centerYAnchor.constraint(equalTo: pageFooterContainer.centerYAnchor),
            pagePillLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 64),
            pagePillLabel.heightAnchor.constraint(equalToConstant: 24),

            leftRule.leadingAnchor.constraint(equalTo: pageFooterContainer.leadingAnchor, constant: 18),
            leftRule.trailingAnchor.constraint(equalTo: pagePillLabel.leadingAnchor, constant: -10),
            leftRule.centerYAnchor.constraint(equalTo: pageFooterContainer.centerYAnchor),
            leftRule.heightAnchor.constraint(equalToConstant: 0.75),

            rightRule.leadingAnchor.constraint(equalTo: pagePillLabel.trailingAnchor, constant: 10),
            rightRule.trailingAnchor.constraint(equalTo: pageFooterContainer.trailingAnchor, constant: -18),
            rightRule.centerYAnchor.constraint(equalTo: pageFooterContainer.centerYAnchor),
            rightRule.heightAnchor.constraint(equalToConstant: 0.75)
        ])

        verticalStack.axis = .vertical
        verticalStack.alignment = .fill
        verticalStack.spacing = 0
        verticalStack.translatesAutoresizingMaskIntoConstraints = false
        verticalStack.addArrangedSubview(textView)
        verticalStack.addArrangedSubview(pageFooterContainer)

        contentView.addSubview(verticalStack)
        NSLayoutConstraint.activate([
            verticalStack.topAnchor.constraint(equalTo: contentView.topAnchor),
            verticalStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            verticalStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            verticalStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        surahNumber: Int,
        content: CachedMushafPageContent,
        pageFooterNumber: Int?,
        playingSurah: Int?,
        playingAyah: Int?,
        config: MushafPageRenderConfig
    ) {
        self.surahNumber = surahNumber
        ayahOffsets = content.offsets
        ayahRanges = content.ayahRanges
        sajdahPillRanges = content.sajdahPillRanges

        textView.showsLineSeparators = config.showLineSeparators
        textView.separatorColor = config.isDark
            ? UIColor.white.withAlphaComponent(0.14)
            : UIColor.black.withAlphaComponent(0.12)
        textView.showsMarginInfo = config.showHizbInfo
        textView.marginMarkers = content.marginMarkers
        textView.marginAccentColor = config.accentUIColor
        textView.marginMutedColor = config.isDark
            ? UIColor.white.withAlphaComponent(0.62)
            : UIColor.black.withAlphaComponent(0.55)

        let desiredRightInset: CGFloat = config.showHizbInfo ? 62 : 16
        if textView.textContainerInset.right != desiredRightInset {
            textView.textContainerInset = UIEdgeInsets(top: 2, left: 14, bottom: 2, right: desiredRightInset)
        }
        textView.attributedText = content.attributed

        updateHighlight(
            playingSurah: playingSurah,
            playingAyah: playingAyah,
            isDark: config.isDark,
            accentColor: config.accentUIColor
        )

        if config.showPageNumbers, let pageNum = pageFooterNumber {
            pageFooterContainer.isHidden = false
            pagePillLabel.text = "  ﴿ \(QuranTextHelper.arabicNumerals(pageNum)) ﴾  "
            let stroke = config.isDark ? UIColor.white.withAlphaComponent(0.24) : UIColor.black.withAlphaComponent(0.18)
            leftRule.backgroundColor = stroke
            rightRule.backgroundColor = stroke
            pagePillLabel.textColor = config.isDark ? UIColor.white.withAlphaComponent(0.82) : UIColor.black.withAlphaComponent(0.75)
            pagePillLabel.backgroundColor = config.isDark ? UIColor.white.withAlphaComponent(0.06) : UIColor.black.withAlphaComponent(0.04)
            pagePillLabel.layer.borderColor = stroke.cgColor
        } else {
            pageFooterContainer.isHidden = true
        }

        textView.setNeedsDisplay()
    }

    func updateHighlight(playingSurah: Int?, playingAyah: Int?, isDark: Bool, accentColor: UIColor) {
        // Refined dark-gold spotlight (#D4AF37) instead of a flat grey selection box
        let gold = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1)
        textView.highlightBarColor = gold
        textView.highlightFillColor = gold.withAlphaComponent(isDark ? 0.10 : 0.16)
        if let pSurah = playingSurah, let pAyah = playingAyah, pSurah == surahNumber {
            textView.highlightedRange = ayahRanges[pAyah]
        } else {
            textView.highlightedRange = nil
        }
    }
}

// MARK: - Continuous 114-Surah Row Index (Seamless Quran-Wide Scrolling + O(1) Navigation)

private enum ContinuousMushafRow {
    case surahHeader(surah: QuranSurah)
    case mushafPage(surah: QuranSurah, chunk: QuranMushafPageChunk, pageFooterNumber: Int?)
}

private struct ContinuousMushafIndex {
    let rows: [ContinuousMushafRow]
    let surahHeaderRow: [Int: Int]
    let pageRowsBySurah: [Int: [(firstAyah: Int, lastAyah: Int, row: Int)]]

    private static var cachedFullIndex: ContinuousMushafIndex?

    static func cached(for surahs: [QuranSurah]) -> ContinuousMushafIndex {
        if surahs.count == 114, let existing = cachedFullIndex {
            return existing
        }
        let built = build(from: surahs)
        if surahs.count == 114 {
            cachedFullIndex = built
        }
        return built
    }

    static func build(from surahs: [QuranSurah]) -> ContinuousMushafIndex {
        // First collect all (surah, chunk) pairs to know exact Mushaf page boundaries across surahs
        var tempEntries: [(surah: QuranSurah, chunks: [QuranMushafPageChunk])] = []
        tempEntries.reserveCapacity(surahs.count)

        var prevJuz = 0
        var prevHizbQ = 0
        for surah in surahs {
            let chunks = QuranMushafPageChunk.chunks(
                for: surah,
                previousSurahLastJuz: prevJuz,
                previousSurahLastHizbQuarter: prevHizbQ
            )
            tempEntries.append((surah, chunks))
            if let last = surah.ayahs.last {
                prevJuz = last.juz
                prevHizbQ = last.hizbQuarter
            }
        }

        // Flatten all page numbers in order to detect end-of-page transitions cleanly
        var flatPageNumbers: [Int] = []
        for entry in tempEntries {
            for chunk in entry.chunks {
                flatPageNumbers.append(chunk.pageNumber)
            }
        }

        var rows: [ContinuousMushafRow] = []
        rows.reserveCapacity(surahs.count + flatPageNumbers.count)
        var surahHeaderRow: [Int: Int] = [:]
        var pageRowsBySurah: [Int: [(firstAyah: Int, lastAyah: Int, row: Int)]] = [:]

        var flatIdx = 0
        for entry in tempEntries {
            let surah = entry.surah
            surahHeaderRow[surah.number] = rows.count
            rows.append(.surahHeader(surah: surah))

            var surahPageRows: [(firstAyah: Int, lastAyah: Int, row: Int)] = []
            surahPageRows.reserveCapacity(entry.chunks.count)
            for chunk in entry.chunks {
                let isLastOnPage = (flatIdx + 1 >= flatPageNumbers.count) || (flatPageNumbers[flatIdx + 1] != chunk.pageNumber)
                let footerNum: Int? = isLastOnPage ? chunk.pageNumber : nil
                let rowIdx = rows.count
                rows.append(.mushafPage(surah: surah, chunk: chunk, pageFooterNumber: footerNum))
                surahPageRows.append((firstAyah: chunk.firstAyahNumber, lastAyah: chunk.lastAyahNumber, row: rowIdx))
                flatIdx += 1
            }
            pageRowsBySurah[surah.number] = surahPageRows
        }

        return ContinuousMushafIndex(
            rows: rows,
            surahHeaderRow: surahHeaderRow,
            pageRowsBySurah: pageRowsBySurah
        )
    }

    func row(forSurah surahNumber: Int, ayahNumber: Int) -> Int {
        if ayahNumber <= 1, let header = surahHeaderRow[surahNumber] {
            return header
        }
        if let list = pageRowsBySurah[surahNumber],
           let match = list.first(where: { ayahNumber >= $0.firstAyah && ayahNumber <= $0.lastAyah }) {
            return match.row
        }
        return surahHeaderRow[surahNumber] ?? 0
    }
}

// MARK: - Continuous 114-Surah 120fps Mushaf Surface (Seamless Multi-Surah Scroll + Live Audio Highlight & Follow)

private struct ContinuousMushafTableView: UIViewRepresentable {
    let allSurahs: [QuranSurah]
    let initialSurahNumber: Int
    let initialAyahNumber: Int
    let config: MushafPageRenderConfig
    let highlightedSurahNumber: Int?
    let highlightedAyahNumber: Int?
    let isAudioPlaying: Bool
    let isTafsirActive: Bool
    let isAutoScrolling: Bool
    let isAutoScrollPaused: Bool
    let pointsPerSecond: CGFloat
    let onVisiblePositionChanged: (Int, Int) -> Void
    let onAutoScrollTickUI: (Double) -> Void
    let onPersistPosition: (Int, Int, Double) -> Void
    let onUserManualDrag: () -> Void
    let onReachedEnd: () -> Void
    let onAyahTapped: (Int, Int) -> Void
    let onCanvasTap: () -> Void
    let isAyahBookmarked: (Int, Int) -> Bool
    let onPlayFromAyah: (Int, Int) -> Void
    let onToggleBookmarkAyah: (Int, Int) -> Void
    let onMarkLastReadAyah: (Int, Int) -> Void
    let onShowSajdahGuide: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UITableView {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.allowsSelection = false
        tableView.showsVerticalScrollIndicator = true
        tableView.alwaysBounceVertical = true
        tableView.scrollsToTop = false
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 460
        tableView.contentInset = UIEdgeInsets(top: 4, left: 0, bottom: isTafsirActive ? 28 : 150, right: 0)
        tableView.register(MushafSurahHeaderCell.self, forCellReuseIdentifier: MushafSurahHeaderCell.reuseId)
        tableView.register(MushafPageTableCell.self, forCellReuseIdentifier: MushafPageTableCell.reuseId)
        tableView.dataSource = context.coordinator
        tableView.delegate = context.coordinator
        tableView.prefetchDataSource = context.coordinator

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleCanvasTap(_:)))
        tap.cancelsTouchesInView = false
        tableView.addGestureRecognizer(tap)

        context.coordinator.tableView = tableView
        context.coordinator.screenScale = UIScreen.main.scale
        context.coordinator.index = ContinuousMushafIndex.cached(for: allSurahs)
        context.coordinator.lastConfig = config
        context.coordinator.lastReportedSurah = initialSurahNumber
        context.coordinator.lastReportedAyah = initialAyahNumber
        context.coordinator.lastHighlightedSurah = highlightedSurahNumber
        context.coordinator.lastHighlightedAyah = highlightedAyahNumber
        context.coordinator.applyInitialScrollIfNeeded()
        return tableView
    }

    func updateUIView(_ uiView: UITableView, context: Context) {
        context.coordinator.parent = self

        let desiredBottomInset: CGFloat = isTafsirActive ? 28 : 150
        if abs(uiView.contentInset.bottom - desiredBottomInset) > 1 {
            uiView.contentInset.bottom = desiredBottomInset
        }

        // Rebuild index only if surahs finished loading asynchronously
        if context.coordinator.index.rows.isEmpty && !allSurahs.isEmpty {
            context.coordinator.index = ContinuousMushafIndex.cached(for: allSurahs)
            UIView.performWithoutAnimation {
                uiView.reloadData()
            }
            context.coordinator.applyInitialScrollIfNeeded()
        }

        // Reload visible 1–2 pages ONLY when visual settings change (script, Tajweed, font size, translation, dark mode)
        if context.coordinator.lastConfig != config {
            let anchorSurah = context.coordinator.lastReportedSurah
            let anchorAyah = context.coordinator.lastReportedAyah
            context.coordinator.lastConfig = config
            context.coordinator.cachedRowHeights.removeAll(keepingCapacity: true)

            UIView.performWithoutAnimation {
                uiView.reloadData()
            }

            if context.coordinator.hasAppliedInitialScroll {
                context.coordinator.scrollToPosition(surah: anchorSurah, ayah: anchorAyah, animated: false)
            }
        }

        // Instant < 0.2ms ayah highlight update + smooth auto-scroll follow when recitation advances!
        let highlightKeyChanged = (context.coordinator.lastHighlightedSurah != highlightedSurahNumber)
            || (context.coordinator.lastHighlightedAyah != highlightedAyahNumber)
        if highlightKeyChanged {
            context.coordinator.lastHighlightedSurah = highlightedSurahNumber
            context.coordinator.lastHighlightedAyah = highlightedAyahNumber
            context.coordinator.refreshVisibleHighlights()

            if isAudioPlaying,
               let pSurah = highlightedSurahNumber,
               let pAyah = highlightedAyahNumber,
               !uiView.isTracking,
               !uiView.isDragging {
                context.coordinator.followPlayingAyah(surah: pSurah, ayah: pAyah)
            }
        }

        context.coordinator.syncDisplayLink()
    }

    static func dismantleUIView(_ uiView: UITableView, coordinator: Coordinator) {
        coordinator.stopDisplayLink()
    }

    final class Coordinator: NSObject, UITableViewDataSource, UITableViewDelegate, UITableViewDataSourcePrefetching {
        var parent: ContinuousMushafTableView
        weak var tableView: UITableView?
        var index = ContinuousMushafIndex(rows: [], surahHeaderRow: [:], pageRowsBySurah: [:])
        var lastConfig: MushafPageRenderConfig?
        var cachedRowHeights: [Int: CGFloat] = [:]
        var screenScale: CGFloat = 3.0
        var hasAppliedInitialScroll = false
        var exactScrollY: CGFloat = 0
        var lastReportedSurah: Int = 1
        var lastReportedAyah: Int = 1
        var lastHighlightedSurah: Int?
        var lastHighlightedAyah: Int?

        private var displayLink: CADisplayLink?
        private var lastTimestamp: CFTimeInterval = 0
        private var lastPosCheckTime: CFTimeInterval = 0
        private var lastUITickTime: CFTimeInterval = 0
        private var lastPersistTime: CFTimeInterval = 0

        init(parent: ContinuousMushafTableView) {
            self.parent = parent
        }

        // MARK: - UITableViewDataSource

        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
            index.rows.count
        }

        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let rowModel = index.rows[indexPath.row]
            switch rowModel {
            case .surahHeader(let surah):
                let cell = tableView.dequeueReusableCell(withIdentifier: MushafSurahHeaderCell.reuseId, for: indexPath) as! MushafSurahHeaderCell
                cell.configure(surah: surah, config: parent.config)
                return cell

            case .mushafPage(let surah, let chunk, let pageFooterNumber):
                let cell = tableView.dequeueReusableCell(withIdentifier: MushafPageTableCell.reuseId, for: indexPath) as! MushafPageTableCell
                let built = MushafPageCache.shared.pageContent(
                    surahNumber: surah.number,
                    chunk: chunk,
                    config: parent.config,
                    screenScale: screenScale
                )
                cell.configure(
                    surahNumber: surah.number,
                    content: built,
                    pageFooterNumber: pageFooterNumber,
                    playingSurah: parent.highlightedSurahNumber,
                    playingAyah: parent.highlightedAyahNumber,
                    config: parent.config
                )
                return cell
            }
        }

        // MARK: - UITableViewDataSourcePrefetching

        func tableView(_ tableView: UITableView, prefetchRowsAt indexPaths: [IndexPath]) {
            let config = parent.config
            let scale = screenScale
            let items: [(Int, QuranMushafPageChunk)] = indexPaths.compactMap { ip in
                guard ip.row >= 0, ip.row < index.rows.count else { return nil }
                if case .mushafPage(let surah, let chunk, _) = index.rows[ip.row] {
                    return (surah.number, chunk)
                }
                return nil
            }
            guard !items.isEmpty else { return }
            Task.detached(priority: .utility) {
                for (surahNum, chunk) in items {
                    _ = MushafPageCache.shared.pageContent(
                        surahNumber: surahNum,
                        chunk: chunk,
                        config: config,
                        screenScale: scale
                    )
                }
            }
        }

        // MARK: - UITableViewDelegate

        func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat {
            if let cached = cachedRowHeights[indexPath.row] {
                return cached
            }
            switch index.rows[indexPath.row] {
            case .surahHeader(let surah):
                return surah.showsBismillahHeader ? 176 : 112
            case .mushafPage(_, let chunk, let footer):
                let totalChars = chunk.ayahs.reduce(0) { $0 + $1.uthmaniText.count }
                let scale = CGFloat(parent.config.fontSize) / 32.0
                let extraMultiplier: CGFloat
                switch parent.config.translationMode {
                case .none: extraMultiplier = 1.0
                case .translationOnly, .transliterationOnly: extraMultiplier = 1.72
                case .both: extraMultiplier = 2.38
                }
                let base = CGFloat(totalChars) * 0.62 * scale * scale * extraMultiplier
                let footerH: CGFloat = (parent.config.showPageNumbers && footer != nil) ? 36 : 0
                return max(220, min(2600, base)) + footerH
            }
        }

        func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
            if cell.bounds.height > 10 {
                cachedRowHeights[indexPath.row] = cell.bounds.height
            }
        }

        // MARK: - Live Audio Highlight Refresh & Auto-Scroll Follow (Screen 2!)

        func refreshVisibleHighlights() {
            guard let tv = tableView else { return }
            for case let cell as MushafPageTableCell in tv.visibleCells {
                cell.updateHighlight(
                    playingSurah: parent.highlightedSurahNumber,
                    playingAyah: parent.highlightedAyahNumber,
                    isDark: parent.config.isDark,
                    accentColor: parent.config.accentUIColor
                )
            }
        }

        func followPlayingAyah(surah: Int, ayah: Int) {
            guard let tv = tableView, !index.rows.isEmpty else { return }
            // Keep top header synced to the reciting surah & ayah
            if surah != lastReportedSurah || ayah != lastReportedAyah {
                lastReportedSurah = surah
                lastReportedAyah = ayah
                parent.onVisiblePositionChanged(surah, ayah)
            }

            let targetRow: Int
            if let list = index.pageRowsBySurah[surah],
               let match = list.first(where: { ayah >= $0.firstAyah && ayah <= $0.lastAyah }) {
                targetRow = match.row
            } else {
                targetRow = index.row(forSurah: surah, ayahNumber: ayah)
            }
            let targetIndexPath = IndexPath(row: targetRow, section: 0)

            // Case 1: The page cell is already visible — smoothly center/reveal the exact highlighted ayah lines!
            if let cell = tv.cellForRow(at: targetIndexPath) as? MushafPageTableCell,
               let range = cell.ayahRanges[ayah],
               range.location < cell.textView.textStorage.length {
                let glyphRange = cell.textView.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                let localRect = cell.textView.layoutManager.boundingRect(forGlyphRange: glyphRange, in: cell.textView.textContainer)
                let rectInTable = cell.textView.convert(
                    localRect.offsetBy(dx: cell.textView.textContainerInset.left, dy: cell.textView.textContainerInset.top),
                    to: tv
                )
                let visibleTop = tv.contentOffset.y + 24
                let visibleBottom = tv.contentOffset.y + tv.bounds.height - 170
                // Scroll smoothly whenever the playing ayah is near the bottom or above the top
                if rectInTable.maxY > visibleBottom || rectInTable.minY < visibleTop {
                    let desiredY = max(0, rectInTable.minY - tv.bounds.height * 0.24)
                    let maxOffset = max(0, tv.contentSize.height + tv.adjustedContentInset.bottom - tv.bounds.height)
                    let clampedY = min(maxOffset, desiredY)
                    tv.setContentOffset(CGPoint(x: 0, y: clampedY), animated: true)
                    exactScrollY = clampedY
                }
                return
            }

            // Case 2: Playing ayah crossed into a new page or new surah — scroll right to it!
            let scrollRow = (ayah == 1) ? (index.surahHeaderRow[surah] ?? targetRow) : targetRow
            tv.scrollToRow(at: IndexPath(row: scrollRow, section: 0), at: .top, animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, weak tv] in
                guard let self, let tv,
                      self.parent.isAudioPlaying,
                      self.parent.highlightedSurahNumber == surah,
                      self.parent.highlightedAyahNumber == ayah,
                      !tv.isTracking, !tv.isDragging else { return }
                self.exactScrollY = tv.contentOffset.y
                if ayah > 1,
                   let cell = tv.cellForRow(at: targetIndexPath) as? MushafPageTableCell,
                   let range = cell.ayahRanges[ayah],
                   range.location < cell.textView.textStorage.length {
                    let glyphRange = cell.textView.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                    let localRect = cell.textView.layoutManager.boundingRect(forGlyphRange: glyphRange, in: cell.textView.textContainer)
                    let rectInTable = cell.textView.convert(
                        localRect.offsetBy(dx: cell.textView.textContainerInset.left, dy: cell.textView.textContainerInset.top),
                        to: tv
                    )
                    let desiredY = max(0, rectInTable.minY - tv.bounds.height * 0.24)
                    let maxOffset = max(0, tv.contentSize.height + tv.adjustedContentInset.bottom - tv.bounds.height)
                    let clampedY = min(maxOffset, desiredY)
                    if abs(clampedY - tv.contentOffset.y) > 20 {
                        tv.setContentOffset(CGPoint(x: 0, y: clampedY), animated: true)
                        self.exactScrollY = clampedY
                    }
                }
            }
        }

        // MARK: - Initial Scroll & Exact Position Navigation

        func applyInitialScrollIfNeeded() {
            guard !hasAppliedInitialScroll, !index.rows.isEmpty else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
                guard let self, let tv = self.tableView, !self.index.rows.isEmpty else { return }
                self.hasAppliedInitialScroll = true
                self.scrollToPosition(
                    surah: self.parent.initialSurahNumber,
                    ayah: self.parent.initialAyahNumber,
                    animated: false
                )
                self.exactScrollY = tv.contentOffset.y
            }
        }

        func scrollToPosition(surah: Int, ayah: Int, animated: Bool) {
            guard let tv = tableView, !index.rows.isEmpty else { return }
            let row = index.row(forSurah: surah, ayahNumber: ayah)
            let indexPath = IndexPath(row: row, section: 0)
            if row == 0 {
                let topY = -tv.adjustedContentInset.top
                tv.setContentOffset(CGPoint(x: 0, y: topY), animated: animated)
                exactScrollY = topY
            } else {
                // Pass 1: Scroll to row and force immediate cell materialization so UITableView learns real heights
                tv.scrollToRow(at: indexPath, at: .top, animated: false)
                tv.layoutIfNeeded()
                // Pass 2: Re-snap to exact top of indexPath now that self-sized row heights are known (0pt drift!)
                tv.scrollToRow(at: indexPath, at: .top, animated: false)
                exactScrollY = tv.contentOffset.y

                // Pass 3: Confirm lock after next layout pass (eliminates 1-page drift on Juz 2..30 jumps!)
                // and apply mid-page fine offset for Juz 4 (3:93), Juz 7 (5:82), Juz 11 (9:93), and bookmarks.
                let isMidPageAyah: Bool = {
                    if ayah > 1, case .mushafPage(_, let chunk, _) = index.rows[row] {
                        return ayah != chunk.firstAyahNumber
                    }
                    return false
                }()

                DispatchQueue.main.async { [weak self, weak tv] in
                    guard let self, let tv, !tv.isTracking, !tv.isDragging else { return }
                    tv.scrollToRow(at: indexPath, at: .top, animated: false)
                    tv.layoutIfNeeded()
                    let rowRect = tv.rectForRow(at: indexPath)
                    var targetY = max(-tv.adjustedContentInset.top, rowRect.origin.y)

                    if isMidPageAyah,
                       let cell = tv.cellForRow(at: indexPath) as? MushafPageTableCell,
                       let match = cell.ayahOffsets.first(where: { $0.ayah == ayah }),
                       match.location < cell.textView.textStorage.length {
                        let glyphIdx = cell.textView.layoutManager.glyphIndexForCharacter(at: match.location)
                        let lineRect = cell.textView.layoutManager.lineFragmentRect(forGlyphAt: glyphIdx, effectiveRange: nil)
                        if lineRect.minY > 4 {
                            targetY += lineRect.minY
                        }
                    }

                    let maxOffset = max(0, tv.contentSize.height + tv.adjustedContentInset.bottom - tv.bounds.height)
                    let finalY = min(maxOffset, targetY)
                    tv.setContentOffset(CGPoint(x: 0, y: finalY), animated: false)
                    self.exactScrollY = finalY
                }
            }

            lastReportedSurah = surah
            lastReportedAyah = max(1, ayah)
            parent.onVisiblePositionChanged(surah, max(1, ayah))
        }

        // MARK: - 120fps CADisplayLink Continuous Auto-Scroll (Flows Across All 114 Surahs!)

        func syncDisplayLink() {
            let shouldRun = parent.isAutoScrolling && !parent.isAutoScrollPaused
            if shouldRun {
                if displayLink == nil {
                    if let tv = tableView {
                        exactScrollY = tv.contentOffset.y
                    }
                    lastTimestamp = 0
                    let link = CADisplayLink(target: self, selector: #selector(handleTick(_:)))
                    link.add(to: .main, forMode: .common)
                    displayLink = link
                }
            } else {
                stopDisplayLink()
            }
        }

        func stopDisplayLink() {
            displayLink?.invalidate()
            displayLink = nil
            lastTimestamp = 0
        }

        @objc private func handleTick(_ link: CADisplayLink) {
            guard let tv = tableView, !index.rows.isEmpty else { return }
            if lastTimestamp == 0 {
                lastTimestamp = link.timestamp
                exactScrollY = tv.contentOffset.y
                return
            }
            let dt = min(0.05, max(0, link.timestamp - lastTimestamp))
            lastTimestamp = link.timestamp

            // Keep sub-pixel accumulator aligned if UITableView self-sizing refined an offset
            if abs(exactScrollY - tv.contentOffset.y) > 2.5 {
                exactScrollY = tv.contentOffset.y
            }

            let maxOffset = max(0, tv.contentSize.height + tv.adjustedContentInset.bottom - tv.bounds.height)
            guard maxOffset > 2 else { return }

            exactScrollY += parent.pointsPerSecond * CGFloat(dt)

            let lastRowIndex = index.rows.count - 1
            let isLastRowVisible = tv.indexPathsForVisibleRows?.contains(IndexPath(row: lastRowIndex, section: 0)) ?? false
            if isLastRowVisible && exactScrollY >= maxOffset {
                exactScrollY = maxOffset
                tv.contentOffset = CGPoint(x: 0, y: maxOffset)
                flushFinalPosition()
                stopDisplayLink()
                parent.onReachedEnd()
                return
            }

            tv.contentOffset = CGPoint(x: 0, y: min(exactScrollY, maxOffset))

            let now = link.timestamp
            if now - lastUITickTime >= 1.0 {
                lastUITickTime = now
                checkVisiblePosition(force: false)
                parent.onAutoScrollTickUI(currentQuarterJuzFraction())
            }

            if now - lastPersistTime >= 8.0 {
                lastPersistTime = now
                parent.onPersistPosition(lastReportedSurah, lastReportedAyah, currentQuarterJuzFraction())
            }
        }

        // MARK: - UIScrollViewDelegate

        private func resolvedAyah(at point: CGPoint, in tableView: UITableView) -> (surah: Int, ayah: Int)? {
            guard let indexPath = tableView.indexPathForRow(at: point),
                  let cell = tableView.cellForRow(at: indexPath) as? MushafPageTableCell,
                  !cell.ayahOffsets.isEmpty else {
                return nil
            }
            let localPoint = tableView.convert(point, to: cell.textView)
            let textPoint = CGPoint(
                x: max(0, localPoint.x - cell.textView.textContainerInset.left),
                y: max(0, localPoint.y - cell.textView.textContainerInset.top)
            )
            let charIndex = cell.textView.layoutManager.characterIndex(
                for: textPoint,
                in: cell.textView.textContainer,
                fractionOfDistanceBetweenInsertionPoints: nil
            )
            var lo = 0
            var hi = cell.ayahOffsets.count - 1
            var foundIdx = 0
            while lo <= hi {
                let mid = (lo + hi) / 2
                if cell.ayahOffsets[mid].location <= charIndex {
                    foundIdx = mid
                    lo = mid + 1
                } else {
                    hi = mid - 1
                }
            }
            return (cell.surahNumber, cell.ayahOffsets[foundIdx].ayah)
        }

        func tableView(
            _ tableView: UITableView,
            contextMenuConfigurationForRowAt indexPath: IndexPath,
            point: CGPoint
        ) -> UIContextMenuConfiguration? {
            guard let hit = resolvedAyah(at: point, in: tableView) else {
                return nil
            }
            let surahNum = hit.surah
            let ayahNum = hit.ayah
            let isBookmarked = parent.isAyahBookmarked(surahNum, ayahNum)
            let surahTitle = parent.allSurahs.first(where: { $0.number == surahNum })?.englishName ?? "Surah \(surahNum)"

            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let playAction = UIAction(
                    title: "Play from Ayah \(ayahNum)",
                    image: UIImage(systemName: "play.fill")
                ) { _ in
                    self?.parent.onPlayFromAyah(surahNum, ayahNum)
                }

                let bookmarkAction = UIAction(
                    title: isBookmarked ? "Remove Bookmark" : "Bookmark Ayah \(ayahNum)",
                    image: UIImage(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                ) { _ in
                    self?.parent.onToggleBookmarkAyah(surahNum, ayahNum)
                }

                let lastReadAction = UIAction(
                    title: "Mark as Last Read",
                    image: UIImage(systemName: "book.fill")
                ) { _ in
                    self?.parent.onMarkLastReadAyah(surahNum, ayahNum)
                }

                var actions = [playAction, bookmarkAction, lastReadAction]
                if QuranSajdahCatalog.isSajdah(surah: surahNum, ayah: ayahNum) {
                    let sajdahAction = UIAction(
                        title: "Sajdah al-Tilawah Du'a",
                        image: UIImage(systemName: "hands.sparkles")
                    ) { _ in
                        self?.parent.onShowSajdahGuide()
                    }
                    actions.append(sajdahAction)
                }

                return UIMenu(
                    title: "\(surahTitle) • Ayah \(ayahNum)",
                    children: actions
                )
            }
        }

        @objc func handleCanvasTap(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended else { return }
            if let tv = tableView {
                let point = gesture.location(in: tv)
                if let indexPath = tv.indexPathForRow(at: point),
                   let cell = tv.cellForRow(at: indexPath) as? MushafPageTableCell,
                   !cell.sajdahPillRanges.isEmpty {
                    let localPoint = tv.convert(point, to: cell.textView)
                    let insetLeft = cell.textView.textContainerInset.left
                    let insetTop = cell.textView.textContainerInset.top
                    let textPoint = CGPoint(
                        x: max(0, localPoint.x - insetLeft),
                        y: max(0, localPoint.y - insetTop)
                    )
                    let layoutManager = cell.textView.layoutManager
                    let textContainer = cell.textView.textContainer
                    layoutManager.ensureLayout(for: textContainer)

                    let tappedCharIndex = layoutManager.characterIndex(
                        for: textPoint,
                        in: textContainer,
                        fractionOfDistanceBetweenInsertionPoints: nil
                    )

                    for pillRange in cell.sajdahPillRanges {
                        guard pillRange.location + pillRange.length <= cell.textView.textStorage.length else { continue }
                        let glyphRange = layoutManager.glyphRange(
                            forCharacterRange: pillRange,
                            actualCharacterRange: nil
                        )
                        guard glyphRange.length > 0 else { continue }

                        // Check both the exact used line fragment rect (reliable for RTL NSTextAttachments)
                        // and the bounding rect, with generous finger-friendly tap padding.
                        let lineUsedRect = layoutManager.lineFragmentUsedRect(
                            forGlyphAt: glyphRange.location,
                            effectiveRange: nil
                        ).offsetBy(dx: insetLeft, dy: insetTop).insetBy(dx: -18, dy: -12)

                        let glyphBoundingRect = layoutManager.boundingRect(
                            forGlyphRange: glyphRange,
                            in: textContainer
                        ).offsetBy(dx: insetLeft, dy: insetTop).insetBy(dx: -18, dy: -12)

                        let charHit = tappedCharIndex >= pillRange.location
                            && tappedCharIndex < pillRange.location + pillRange.length

                        if lineUsedRect.contains(localPoint) || glyphBoundingRect.contains(localPoint) || charHit {
                            parent.onShowSajdahGuide()
                            return
                        }
                    }
                }
                if parent.isTafsirActive, let hit = resolvedAyah(at: point, in: tv) {
                    parent.onAyahTapped(hit.surah, hit.ayah)
                }
            }
            parent.onCanvasTap()
        }

        func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
            false
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            if parent.isAutoScrolling && !parent.isAutoScrollPaused {
                parent.onUserManualDrag()
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if displayLink == nil {
                exactScrollY = scrollView.contentOffset.y
                checkVisiblePosition(force: false)
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            exactScrollY = scrollView.contentOffset.y
            checkVisiblePosition(force: true)
            flushFinalPosition()
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate {
                exactScrollY = scrollView.contentOffset.y
                checkVisiblePosition(force: true)
                flushFinalPosition()
            }
        }

        private func currentQuarterJuzFraction() -> Double {
            guard let surah = parent.allSurahs.first(where: { $0.number == lastReportedSurah }) else {
                return 0
            }
            return Double(lastReportedAyah) / Double(max(1, surah.ayahCount))
        }

        func flushFinalPosition() {
            parent.onPersistPosition(lastReportedSurah, lastReportedAyah, currentQuarterJuzFraction())
        }

        private func checkVisiblePosition(force: Bool) {
            guard let tv = tableView, !index.rows.isEmpty else { return }
            let now = CACurrentMediaTime()
            if !force && (now - lastPosCheckTime) < 0.25 {
                return
            }
            lastPosCheckTime = now

            let probePoint = CGPoint(x: tv.bounds.width * 0.5, y: max(0, tv.contentOffset.y) + 44)
            guard let indexPath = tv.indexPathForRow(at: probePoint) ?? tv.indexPathsForVisibleRows?.first,
                  indexPath.row >= 0, indexPath.row < index.rows.count else {
                return
            }

            let visibleSurah: Int
            var visibleAyah: Int

            switch index.rows[indexPath.row] {
            case .surahHeader(let surah):
                visibleSurah = surah.number
                visibleAyah = 1

            case .mushafPage(let surah, let chunk, _):
                visibleSurah = surah.number
                visibleAyah = chunk.firstAyahNumber
                if let cell = tv.cellForRow(at: indexPath) as? MushafPageTableCell, !cell.ayahOffsets.isEmpty {
                    let localPoint = tv.convert(probePoint, to: cell.textView)
                    let charIndex = cell.textView.layoutManager.characterIndex(
                        for: CGPoint(x: max(0, localPoint.x), y: max(0, localPoint.y)),
                        in: cell.textView.textContainer,
                        fractionOfDistanceBetweenInsertionPoints: nil
                    )
                    var lo = 0
                    var hi = cell.ayahOffsets.count - 1
                    var foundIdx = 0
                    while lo <= hi {
                        let mid = (lo + hi) / 2
                        if cell.ayahOffsets[mid].location <= charIndex {
                            foundIdx = mid
                            lo = mid + 1
                        } else {
                            hi = mid - 1
                        }
                    }
                    visibleAyah = cell.ayahOffsets[foundIdx].ayah
                }
            }

            if visibleSurah != lastReportedSurah || visibleAyah != lastReportedAyah {
                lastReportedSurah = visibleSurah
                lastReportedAyah = visibleAyah
                parent.onVisiblePositionChanged(visibleSurah, visibleAyah)
            }
        }
    }
}

/// Disables iOS status-bar tap-to-scroll-to-top on an enclosing SwiftUI `ScrollView`
/// so readers never accidentally lose their Quran position by tapping near the top edge.
private struct DisableStatusBarScrollToTop: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isHidden = true
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            var cursor = uiView.superview
            while let current = cursor {
                if let scrollView = current as? UIScrollView {
                    scrollView.scrollsToTop = false
                    break
                }
                cursor = current.superview
            }
        }
    }
}

/// Native iOS AirPlay / Bluetooth audio output picker (`AVRoutePickerView`).
private struct AirPlayRoutePickerButton: UIViewRepresentable {
    let tintColor: UIColor

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = tintColor
        picker.activeTintColor = tintColor
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = tintColor
        uiView.activeTintColor = tintColor
    }
}

/// QuranMajeed-style dual-wave center drag handle for the resizable Tafsir split-pane divider.
private struct TafsirWaveHandle: View {
    let color: Color

    var body: some View {
        ZStack {
            wavePath(offsetY: -2.2)
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            wavePath(offsetY: 2.2)
                .stroke(color.opacity(0.65), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 38, height: 14)
    }

    private func wavePath(offsetY: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 1, y: 7 + offsetY))
            p.addCurve(
                to: CGPoint(x: 19, y: 7 + offsetY),
                control1: CGPoint(x: 7, y: 1.5 + offsetY),
                control2: CGPoint(x: 13, y: 1.5 + offsetY)
            )
            p.addCurve(
                to: CGPoint(x: 37, y: 7 + offsetY),
                control1: CGPoint(x: 25, y: 12.5 + offsetY),
                control2: CGPoint(x: 31, y: 12.5 + offsetY)
            )
        }
    }
}

// MARK: - Full-Screen Quran Reader View (Mushaf Lines + Verse Cards + 120fps Auto-Scroll + Draggable Tafsir)

struct QuranReaderView: View {
    @EnvironmentObject private var quranManager: QuranManager
    @EnvironmentObject private var audioManager: QuranAudioManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.dismiss) private var dismiss

    @State private var currentSurahNumber: Int
    /// Night Parchment (#14120E) vs. pure OLED black reading background (dark mode only).
    @AppStorage("quranReader.nightParchment") private var useNightParchment: Bool = false
    @State private var currentVisibleAyah: Int
    @State private var anchorSurahNumber: Int
    @State private var anchorAyahNumber: Int
    @State private var initialScrollFraction: Double
    @State private var jumpTargetAyah: Int?
    @State private var navigationToken: Int = 0

    // Auto-scroll state (UI pill updated at 1Hz only — zero per-frame SwiftUI churn!)
    @State private var isAutoScrollMode: Bool = false
    @State private var isAutoScrollPaused: Bool = false
    @State private var scrollFractionForUI: Double = 0

    // Draft font sizes for buttery 120fps slider dragging (commits on finger lift)
    @State private var draftFontSize: Double = 32
    @State private var draftTranslationFontSize: Double = 15
    @State private var draftTafsirFontSize: Double = 22

    // Resizable Split-Pane Tafsir State (Screens 2–4: drag divider up/down!)
    @State private var tafsirSelectedSurah: Int? = nil
    @State private var tafsirSelectedAyah: Int? = nil
    @State private var draftTafsirFraction: Double = 0.36
    @State private var dragStartTafsirFraction: Double? = nil

    // Reader Audio Player Auto-Hide (hides after 3s, tap screen to bring back!)
    @State private var isAudioPlayerBarVisible: Bool = true
    @State private var audioBarAutoHideTask: Task<Void, Never>?
    @State private var isScrubbingAudio: Bool = false
    @State private var draftAudioScrubTime: Double = 0

    // Sheets & dialogs
    @State private var isShowingBookmarksSheet: Bool = false
    @State private var isShowingMoreSettingsSheet: Bool = false
    @State private var isShowingAudioConfigSheet: Bool = false
    @State private var isShowingNowPlayingSheet: Bool = false
    @State private var isShowingPaceSheet: Bool = false
    @State private var isShowingSurahJumpSheet: Bool = false
    @State private var isShowingJuzJumpSheet: Bool = false
    @State private var isShowingSajdahGuideSheet: Bool = false
    @State private var isShowingTypographySheet: Bool = false
    @State private var quickJumpTab: Int = 0 // 0 = Juz (1-30), 1 = Page (1-604)
    @State private var quickJumpPageText: String = ""
    @State private var surahJumpSearch: String = ""

    @AppStorage("quranArabicFontScale") private var arabicFontScaleRaw: String = "M"
    @AppStorage("quranShowTranslation") private var showEnglishTranslation: Bool = true

    private enum ReaderArabicFontScale: String, CaseIterable, Identifiable {
        case s = "S"
        case m = "M"
        case l = "L"
        case xl = "XL"

        var id: String { rawValue }

        var pointSize: Double {
            switch self {
            case .s: return 24.0
            case .m: return 28.0
            case .l: return 32.0
            case .xl: return 36.0
            }
        }
    }
    @State private var bookmarkNoteDraft: String = ""
    @State private var isShowingAddBookmarkAlert: Bool = false

    // Verse-card auto-scroll timer fallback
    @State private var verseAutoScrollTask: Task<Void, Never>?
    @State private var lastTrackedReaderPage: Int? = nil

    init(surahNumber: Int, startAyah: Int = 1, initialScrollFraction: Double = 0) {
        let clampedSurah = max(1, min(114, surahNumber))
        let clampedAyah = max(1, startAyah)
        _currentSurahNumber = State(initialValue: clampedSurah)
        _currentVisibleAyah = State(initialValue: clampedAyah)
        _anchorSurahNumber = State(initialValue: clampedSurah)
        _anchorAyahNumber = State(initialValue: clampedAyah)
        _initialScrollFraction = State(initialValue: initialScrollFraction)
        _scrollFractionForUI = State(initialValue: initialScrollFraction)
        _jumpTargetAyah = State(initialValue: clampedAyah > 1 ? clampedAyah : nil)
    }

    private var surah: QuranSurah? {
        quranManager.surah(number: currentSurahNumber)
    }

    private var currentAyahModel: QuranAyah? {
        quranManager.ayah(surahNumber: currentSurahNumber, ayahNumber: currentVisibleAyah) ?? surah?.ayahs.first
    }

    private var isTafsirVisible: Bool {
        quranManager.selectedTafsir != .none
    }

    /// The active Surah shown in the bottom Tafsir pane (follows audio if playing, else tapped ayah, else top visible ayah).
    private var activeTafsirSurah: Int {
        if audioManager.isPlaying, let pSurah = audioManager.currentSurahNumber {
            return pSurah
        }
        return tafsirSelectedSurah ?? currentSurahNumber
    }

    /// The active Ayah shown in the bottom Tafsir pane.
    private var activeTafsirAyah: Int {
        if audioManager.isPlaying, let pAyah = audioManager.currentPlayingAyah {
            return pAyah
        }
        return tafsirSelectedAyah ?? currentVisibleAyah
    }

    private var tafsirSyncKey: String {
        "\(quranManager.selectedTafsir.rawValue)-\(activeTafsirSurah)-\(activeTafsirAyah)"
    }

    /// Maps `minutesPerJuz` (5...120) into smooth scroll speed in points/sec.
    private var autoScrollPointsPerSecond: CGFloat {
        let pace = max(5.0, min(120.0, quranManager.minutesPerJuz))
        let fontScale = max(0.65, quranManager.fontSize / 32.0)
        return CGFloat((30.0 / pace) * 26.0 * fontScale)
    }

    /// Estimated remaining seconds in the current ¼ Juz (Rub') at the active `minutesPerJuz` pace.
    private var quarterJuzRemainingSeconds: Int {
        let quarterDurationSeconds = (quranManager.minutesPerJuz / 4.0) * 60.0
        let remainingFraction = max(0.02, 1.0 - scrollFractionForUI)
        return max(1, Int((quarterDurationSeconds * remainingFraction).rounded()))
    }

    var body: some View {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        // Dark reading surface: pure OLED black or warm low-glare Night Parchment (#14120E)
        let darkBg = useNightParchment ? Color(red: 0.078, green: 0.071, blue: 0.055) : Color.black
        let bg = isDark ? darkBg : Color(red: 0.98, green: 0.97, blue: 0.94)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        ZStack(alignment: .bottom) {
            bg.ignoresSafeArea()

            VStack(spacing: 0) {
                // 1. Top Live Prayer Strip (Isolated child view so 15s prayer ticks never re-render reader)
                ReaderPrayerStatusStrip(isDark: isDark, accent: accent)

                // 2. Surah / Juz / Page Header Bar
                readerNavigationHeader(
                    isDark: isDark,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    border: border
                )

                // 3. Main Reading Surface (+ Optional Draggable Split-Pane Tafsir Panel!)
                if let surah, !quranManager.surahs.isEmpty {
                    GeometryReader { readerGeo in
                        let totalH = max(240, readerGeo.size.height)
                        let clampedTafsirH = min(totalH * 0.72, max(120, totalH * draftTafsirFraction))
                        let hasActiveAudio = audioManager.currentSurahNumber != nil && (audioManager.isPlaying || audioManager.currentTime > 0)
                        let highlightSurah: Int? = hasActiveAudio
                            ? audioManager.currentSurahNumber
                            : (isTafsirVisible ? activeTafsirSurah : nil)
                        let highlightAyah: Int? = hasActiveAudio
                            ? audioManager.currentPlayingAyah
                            : (isTafsirVisible ? activeTafsirAyah : nil)

                        VStack(spacing: 0) {
                            if quranManager.readingLayout == .mushafLines {
                                let pageConfig = MushafPageRenderConfig(
                                    style: quranManager.scriptStyle,
                                    isTajweed: quranManager.isTajweedActive,
                                    fontSize: quranManager.fontSize,
                                    translationMode: quranManager.translationDisplayMode,
                                    translationFontSize: quranManager.translationFontSize,
                                    showLineSeparators: quranManager.showLineSeparators,
                                    showPageNumbers: quranManager.showPageNumbers,
                                    showHizbInfo: quranManager.showHizbInfo,
                                    isDark: isDark,
                                    accentRaw: themeManager.accentTheme.rawValue,
                                    accentUIColor: UIColor(accent)
                                )
                                ContinuousMushafTableView(
                                    allSurahs: quranManager.surahs,
                                    initialSurahNumber: anchorSurahNumber,
                                    initialAyahNumber: anchorAyahNumber,
                                    config: pageConfig,
                                    highlightedSurahNumber: highlightSurah,
                                    highlightedAyahNumber: highlightAyah,
                                    isAudioPlaying: audioManager.isPlaying,
                                    isTafsirActive: isTafsirVisible,
                                    isAutoScrolling: isAutoScrollMode,
                                    isAutoScrollPaused: isAutoScrollPaused,
                                    pointsPerSecond: autoScrollPointsPerSecond,
                                    onVisiblePositionChanged: { newSurah, newAyah in
                                        if currentSurahNumber != newSurah {
                                            currentSurahNumber = newSurah
                                            tafsirSelectedSurah = nil
                                            tafsirSelectedAyah = nil
                                        }
                                        if currentVisibleAyah != newAyah {
                                            currentVisibleAyah = newAyah
                                        }
                                        if let page = quranManager.ayah(surahNumber: newSurah, ayahNumber: newAyah)?.page {
                                            if let prev = lastTrackedReaderPage, prev != page {
                                                quranManager.recordReaderPageTransition(to: page)
                                            }
                                            lastTrackedReaderPage = page
                                        }
                                    },
                                    onAutoScrollTickUI: { frac in
                                        scrollFractionForUI = frac
                                    },
                                    onPersistPosition: { sNum, ayah, frac in
                                        scrollFractionForUI = frac
                                        quranManager.updateLastRead(
                                            surahNumber: sNum,
                                            ayahNumber: ayah,
                                            scrollFraction: frac
                                        )
                                    },
                                    onUserManualDrag: {
                                        isAutoScrollPaused = true
                                    },
                                    onReachedEnd: {
                                        isAutoScrollPaused = true
                                    },
                                    onAyahTapped: { tappedSurah, tappedAyah in
                                        tafsirSelectedSurah = tappedSurah
                                        tafsirSelectedAyah = tappedAyah
                                    },
                                    onCanvasTap: {
                                        handleReaderCanvasTap()
                                    },
                                    isAyahBookmarked: { sNum, aNum in
                                        quranManager.isBookmarked(surahNumber: sNum, ayahNumber: aNum)
                                    },
                                    onPlayFromAyah: { sNum, aNum in
                                        let targetSurah = quranManager.surah(number: sNum)
                                        withAnimation(.snappy(duration: 0.25)) {
                                            audioManager.play(
                                                surahNumber: sNum,
                                                startAyah: aNum,
                                                englishName: targetSurah?.englishName,
                                                arabicName: targetSurah?.arabicName
                                            )
                                        }
                                    },
                                    onToggleBookmarkAyah: { sNum, aNum in
                                        quranManager.toggleBookmark(surahNumber: sNum, ayahNumber: aNum)
                                    },
                                    onMarkLastReadAyah: { sNum, aNum in
                                        let total = max(1, quranManager.surah(number: sNum)?.ayahCount ?? 1)
                                        let frac = Double(aNum) / Double(total)
                                        currentSurahNumber = sNum
                                        currentVisibleAyah = aNum
                                        scrollFractionForUI = frac
                                        quranManager.updateLastRead(
                                            surahNumber: sNum,
                                            ayahNumber: aNum,
                                            scrollFraction: frac
                                        )
                                    },
                                    onShowSajdahGuide: {
                                        isShowingSajdahGuideSheet = true
                                    }
                                )
                                .id("continuous-mushaf-\(navigationToken)")
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                verseCardsBody(
                                    surah: surah,
                                    isDark: isDark,
                                    card: card,
                                    primaryText: primaryText,
                                    secondaryText: secondaryText,
                                    border: border,
                                    accent: accent
                                )
                                .id("verse-cards-\(surah.number)-\(navigationToken)")
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }

                            if isTafsirVisible {
                                tafsirSplitPane(
                                    availableHeight: totalH,
                                    panelHeight: clampedTafsirH,
                                    isDark: isDark,
                                    bg: bg,
                                    primaryText: primaryText,
                                    secondaryText: secondaryText,
                                    border: border,
                                    accent: accent
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Spacer()
                    ProgressView("Loading Quran...")
                        .tint(accent)
                    Spacer()
                }
            }

            // Floating Top Quarter-Juz Remaining Timer Pill when Auto-Scrolling (Screen 2)
            if isAutoScrollMode {
                VStack {
                    quarterJuzPacingPill(accent: accent)
                        .padding(.top, 30)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Bottom Floating Control Bar (Auto-Scroll Pill vs Auto-Hiding Audio Player Dock vs Standard Toolbar)
            VStack(spacing: 8) {
                if isAutoScrollMode {
                    autoScrollControlPill(accent: accent)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if audioManager.currentSurahNumber != nil {
                    if isAudioPlayerBarVisible {
                        readerAudioPlayerDock(
                            isDark: isDark,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            border: border,
                            accent: accent
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                } else {
                    standardBottomToolbar(
                        isDark: isDark,
                        primaryText: primaryText,
                        secondaryText: secondaryText,
                        border: border,
                        accent: accent
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, audioManager.currentSurahNumber != nil && !isAutoScrollMode ? 0 : 6)
        }
        .navigationBarHidden(true)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            draftFontSize = quranManager.fontSize
            draftTranslationFontSize = quranManager.translationFontSize
            draftTafsirFontSize = quranManager.tafsirFontSize
            draftTafsirFraction = quranManager.tafsirPanelFraction
            updateIdleTimer()
            quranManager.updateLastRead(
                surahNumber: currentSurahNumber,
                ayahNumber: currentVisibleAyah,
                scrollFraction: initialScrollFraction
            )
            if audioManager.currentSurahNumber != nil {
                revealAudioBarAndScheduleHide()
            }
            if isTafsirVisible {
                quranManager.ensureTafsirLoaded(surahNumber: activeTafsirSurah, ayahNumber: activeTafsirAyah)
            }
        }
        .onChange(of: quranManager.fontSize) { _, newVal in
            if abs(draftFontSize - newVal) >= 0.5 {
                draftFontSize = newVal
            }
        }
        .onChange(of: quranManager.translationFontSize) { _, newVal in
            if abs(draftTranslationFontSize - newVal) >= 0.5 {
                draftTranslationFontSize = newVal
            }
        }
        .onChange(of: quranManager.tafsirFontSize) { _, newVal in
            if abs(draftTafsirFontSize - newVal) >= 0.5 {
                draftTafsirFontSize = newVal
            }
        }
        .onChange(of: tafsirSyncKey) { _, _ in
            if isTafsirVisible {
                quranManager.ensureTafsirLoaded(surahNumber: activeTafsirSurah, ayahNumber: activeTafsirAyah)
            }
        }
        .onChange(of: audioManager.currentSurahNumber) { _, activeSurah in
            if activeSurah != nil {
                revealAudioBarAndScheduleHide()
            } else {
                cancelAudioBarAutoHide()
                isAudioPlayerBarVisible = true
            }
        }
        .onChange(of: isShowingAudioConfigSheet) { _, open in
            if open {
                cancelAudioBarAutoHide()
            } else if audioManager.currentSurahNumber != nil {
                scheduleAudioBarAutoHide()
            }
        }
        .onChange(of: isShowingBookmarksSheet) { _, open in
            if open {
                cancelAudioBarAutoHide()
            } else if audioManager.currentSurahNumber != nil {
                scheduleAudioBarAutoHide()
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            stopVerseCardAutoScroll()
            cancelAudioBarAutoHide()
            quranManager.updateLastRead(
                surahNumber: currentSurahNumber,
                ayahNumber: currentVisibleAyah,
                scrollFraction: scrollFractionForUI
            )
        }
        .onChange(of: isAutoScrollMode) { _, _ in
            updateIdleTimer()
        }
        .onChange(of: quranManager.disableStandbyWhileReading) { _, _ in
            updateIdleTimer()
        }
        .sheet(isPresented: $isShowingBookmarksSheet) {
            readerBookmarksSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingMoreSettingsSheet) {
            readerQuickSettingsSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingAudioConfigSheet) {
            readerAudioConfigSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingNowPlayingSheet) {
            QuranNowPlayingSheet()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingSurahJumpSheet) {
            surahQuickJumpSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingJuzJumpSheet) {
            juzQuickJumpSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingSajdahGuideSheet) {
            SajdahGuideSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingTypographySheet) {
            readerTypographySheet
                .presentationDetents([.height(255)])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: arabicFontScaleRaw) { _, newRaw in
            if let scale = ReaderArabicFontScale(rawValue: newRaw) {
                quranManager.fontSize = scale.pointSize
                draftFontSize = scale.pointSize
            }
        }
        .onChange(of: showEnglishTranslation) { _, show in
            applyTranslationVisibility(show)
        }
        .sheet(isPresented: $isShowingPaceSheet) {
            customScrollPaceSheet
                .presentationDetents([.height(320)])
                .presentationDragIndicator(.visible)
        }
        .alert("Add Bookmark", isPresented: $isShowingAddBookmarkAlert) {
            TextField("Optional label (e.g., Morning Wird)", text: $bookmarkNoteDraft)
            Button("Cancel", role: .cancel) { bookmarkNoteDraft = "" }
            Button("Save") {
                quranManager.addBookmark(
                    surahNumber: currentSurahNumber,
                    ayahNumber: currentVisibleAyah,
                    label: bookmarkNoteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                bookmarkNoteDraft = ""
            }
        } message: {
            Text("Save \(surah?.englishName ?? "Surah \(currentSurahNumber)") • Ayah \(currentVisibleAyah)")
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = quranManager.disableStandbyWhileReading || isAutoScrollMode
    }

    // MARK: - Top Surah / Juz / Page Header (Separate Juz vs Surah Pickers + Clean Hizb Info)

    private func readerNavigationHeader(
        isDark: Bool,
        primaryText: Color,
        secondaryText: Color,
        border: Color
    ) -> some View {
        let juzNum = currentAyahModel?.juz ?? surah?.firstJuz ?? 1
        let pageNum = currentAyahModel?.page ?? surah?.firstPage ?? 1
        let hizbQuarter = currentAyahModel?.hizbQuarter ?? 1
        let hizbNum = ((hizbQuarter - 1) / 4) + 1
        let isSajda = (currentAyahModel?.isSajda ?? false)
            || QuranSajdahCatalog.isSajdah(surah: currentSurahNumber, ayah: currentVisibleAyah)
        let warmGold = Color(red: 0.831, green: 0.686, blue: 0.216)

        return HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(primaryText)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }

            // Juz Picker Button (Opens Juz & Page Quick-Jump sheet on Juz tab)
            Button {
                quickJumpTab = 0
                quickJumpPageText = "\(pageNum)"
                isShowingJuzJumpSheet = true
            } label: {
                Text(QuranTextHelper.juzArabicTitle(for: juzNum))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(primaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(primaryText.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Spacer()

            // Center Page / Hizb / Interactive Sajdah Pill
            VStack(spacing: 1) {
                Button {
                    quickJumpTab = 1
                    quickJumpPageText = "\(pageNum)"
                    isShowingJuzJumpSheet = true
                } label: {
                    if quranManager.showPageNumbers {
                        HStack(spacing: 3) {
                            Text("p.\(pageNum)")
                                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(primaryText.opacity(0.88))
                            Text("(\(QuranTextHelper.arabicNumerals(pageNum)))")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(secondaryText)
                        }
                    }
                }
                .buttonStyle(.plain)

                if isSajda {
                    Button {
                        isShowingSajdahGuideSheet = true
                    } label: {
                        Text("Sajdah ۩")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(warmGold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(warmGold.opacity(0.16), in: Capsule())
                            .overlay(Capsule().stroke(warmGold.opacity(0.45), lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            isShowingSajdahGuideSheet = true
                        } label: {
                            Label("Sajdah al-Tilawah Du'a", systemImage: "hands.sparkles")
                        }
                    }
                } else if quranManager.showHizbInfo {
                    Button {
                        quickJumpTab = 1
                        quickJumpPageText = "\(pageNum)"
                        isShowingJuzJumpSheet = true
                    } label: {
                        Text("Hizb \(hizbNum)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(secondaryText.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            // Compact Aa Typography Settings Button (Arabic S/M/L/XL + Translation Toggle)
            Button {
                showEnglishTranslation = quranManager.showTranslation
                isShowingTypographySheet = true
            } label: {
                Image(systemName: "textformat.size")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(primaryText)
                    .frame(width: 30, height: 30)
                    .background(primaryText.opacity(0.06), in: Circle())
                    .overlay(Circle().stroke(border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reader Typography Settings")

            // Reader background toggle: OLED Black <-> Night Parchment (dark mode only)
            if isDark {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        useNightParchment.toggle()
                    }
                } label: {
                    Image(systemName: useNightParchment ? "book.closed.fill" : "moon.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(useNightParchment ? Color(red: 0.831, green: 0.686, blue: 0.216) : primaryText)
                        .frame(width: 30, height: 30)
                        .background(primaryText.opacity(0.06), in: Circle())
                        .overlay(Circle().stroke(border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(useNightParchment ? "Night Parchment background" : "OLED Black background")
            }

            // Surah Picker Button (Opens Jump to Surah sheet!)
            Button {
                isShowingSurahJumpSheet = true
            } label: {
                Text(surah?.arabicName ?? "")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(primaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(primaryText.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isDark ? Color(white: 0.12) : Color(white: 0.94))
        .overlay(alignment: .bottom) {
            Rectangle().fill(border).frame(height: 0.5)
        }
    }

    // MARK: - Quarter-Juz Remaining Floating Pill (Screen 2)

    private func quarterJuzPacingPill(accent: Color) -> some View {
        let mins = quarterJuzRemainingSeconds / 60
        let secs = quarterJuzRemainingSeconds % 60

        return VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.25), lineWidth: 2.5)
                    .frame(width: 34, height: 34)
                Circle()
                    .trim(from: 0, to: scrollFractionForUI)
                    .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .frame(width: 34, height: 34)
                    .rotationEffect(.degrees(-90))
                Image(systemName: isAutoScrollPaused ? "pause.fill" : "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
            }

            Text("¼ Juz: \(mins)m \(secs)s remaining")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.black.opacity(0.84), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
    }

    // MARK: - Verse Cards Body

    private func verseCardsBody(
        surah: QuranSurah,
        isDark: Bool,
        card: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let baseUIColor: UIColor = isDark ? .white : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        let uiFont = quranManager.scriptStyle.uiFont(size: CGFloat(quranManager.fontSize))
        let prevSurahLastAyah = surah.number > 1 ? quranManager.surah(number: surah.number - 1)?.ayahs.last : nil

        let titleNS = NSAttributedString(
            string: surah.arabicName,
            attributes: [
                .font: quranManager.scriptStyle.uiFont(size: CGFloat(max(44, quranManager.fontSize + 16))),
                .foregroundColor: baseUIColor,
                .strokeColor: baseUIColor,
                .strokeWidth: -3.2
            ]
        )
        let boldSurahTitle = (try? AttributedString(titleNS, including: \.uiKit)) ?? AttributedString(surah.arabicName)
        let cartoucheGold = Color(red: 0.831, green: 0.686, blue: 0.216)

        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: true) {
                LazyVStack(spacing: 12) {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            EightPointStar()
                                .stroke(cartoucheGold.opacity(0.45), lineWidth: 1)
                                .background(EightPointStar().fill(cartoucheGold.opacity(0.14)))
                                .frame(width: 18, height: 18)

                            Text(boldSurahTitle)
                                .multilineTextAlignment(.center)
                                .lineLimit(1)
                                .minimumScaleFactor(0.55)

                            EightPointStar()
                                .stroke(cartoucheGold.opacity(0.45), lineWidth: 1)
                                .background(EightPointStar().fill(cartoucheGold.opacity(0.14)))
                                .frame(width: 18, height: 18)
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 10)
                        .background(cartoucheGold.opacity(0.06), in: CartoucheShape())
                        .overlay(
                            CartoucheShape()
                                .stroke(cartoucheGold.opacity(0.45), lineWidth: 1.2)
                        )
                        .overlay(
                            CartoucheShape()
                                .stroke(cartoucheGold.opacity(0.24), lineWidth: 0.65)
                                .padding(4)
                        )

                        IslamicGeometricDivider(color: cartoucheGold.opacity(0.85))
                            .frame(maxWidth: 220)

                        Text("\(surah.englishName) — \(surah.englishTranslation)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(secondaryText)

                        if surah.showsBismillahHeader {
                            Text(quranManager.scriptStyle.usesIndoPakText
                                 ? "بِسۡمِ اللهِ الرَّحۡمٰنِ الرَّحِيۡمِ"
                                 : "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ")
                                .font(quranManager.scriptStyle.swiftUIFont(size: CGFloat(max(24, quranManager.fontSize - 2))))
                                .foregroundStyle(accent)
                                .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(cartoucheGold.opacity(0.22), lineWidth: 1)
                    )

                    ForEach(surah.ayahs) { ayah in
                        let isMarked = quranManager.isBookmarked(surahNumber: surah.number, ayahNumber: ayah.number)
                        let isCurrentlyReciting = (audioManager.currentSurahNumber == surah.number)
                            && (audioManager.currentPlayingAyah == ayah.number)
                            && (audioManager.isPlaying || audioManager.currentTime > 0)
                        let rawText = quranManager.displayText(for: ayah, in: surah.number)
                        let prevAyah: QuranAyah? = ayah.number > 1
                            ? (ayah.number - 2 < surah.ayahs.count ? surah.ayahs[ayah.number - 2] : nil)
                            : prevSurahLastAyah
                        let isJuzStart = (prevAyah == nil) || (ayah.juz != prevAyah!.juz)
                        let isHizbQStart = (prevAyah == nil) || (ayah.hizbQuarter != prevAyah!.hizbQuarter)
                        let hizbNum = ((ayah.hizbQuarter - 1) / 4) + 1

                        VStack(alignment: .trailing, spacing: 12) {
                            HStack {
                                // Clean Arabic Circle Badge + Reference
                                ZStack {
                                    Circle()
                                        .stroke(primaryText.opacity(0.65), lineWidth: 1.2)
                                        .frame(width: 28, height: 28)
                                    Text(QuranTextHelper.arabicNumerals(ayah.number))
                                        .font(.system(size: ayah.number >= 100 ? 10 : 12, weight: .semibold))
                                        .foregroundStyle(primaryText)
                                }

                                Text("\(surah.number):\(ayah.number)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(accent)

                                if quranManager.showHizbInfo && isJuzStart {
                                    Text("✽ الجزء \(QuranTextHelper.arabicNumerals(ayah.juz)) • الحزب \(QuranTextHelper.arabicNumerals(hizbNum))")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(accent)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(accent.opacity(0.14), in: Capsule())
                                } else if quranManager.showHizbInfo && isHizbQStart {
                                    Text("✽ الحزب \(QuranTextHelper.arabicNumerals(hizbNum))")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(secondaryText)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(primaryText.opacity(0.06), in: Capsule())
                                }

                                Spacer()

                                Button {
                                    quranManager.toggleBookmark(surahNumber: surah.number, ayahNumber: ayah.number)
                                } label: {
                                    Image(systemName: isMarked ? "bookmark.fill" : "bookmark")
                                        .font(.subheadline)
                                        .foregroundStyle(isMarked ? accent : secondaryText)
                                }
                                .buttonStyle(.plain)

                                ShareLink(item: "\(ayah.uthmaniText)\n\n\"\(ayah.englishText)\"\n— Quran \(surah.englishName) \(surah.number):\(ayah.number)") {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.subheadline)
                                        .foregroundStyle(secondaryText)
                                }
                            }

                            if quranManager.isTajweedActive {
                                Text(TajweedParser.swiftUIAttributedString(
                                    from: rawText,
                                    font: uiFont,
                                    baseColor: baseUIColor,
                                    isDark: isDark
                                ))
                                .multilineTextAlignment(.trailing)
                                .lineSpacing(10)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .environment(\.layoutDirection, .rightToLeft)
                            } else {
                                Text(rawText)
                                    .font(quranManager.scriptStyle.swiftUIFont(size: CGFloat(quranManager.fontSize)))
                                    .foregroundStyle(primaryText)
                                    .multilineTextAlignment(.trailing)
                                    .lineSpacing(10)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                    .environment(\.layoutDirection, .rightToLeft)
                            }

                            if QuranSajdahCatalog.isSajdah(surah: surah.number, ayah: ayah.number) || ayah.isSajda {
                                HStack {
                                    Spacer()
                                    Text("سجدة")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(cartoucheGold)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 3.5)
                                        .background(cartoucheGold.opacity(0.16), in: Capsule())
                                        .overlay(Capsule().stroke(cartoucheGold.opacity(0.48), lineWidth: 0.85))
                                        .contentShape(Capsule())
                                        .highPriorityGesture(
                                            TapGesture().onEnded {
                                                isShowingSajdahGuideSheet = true
                                            }
                                        )
                                        .contextMenu {
                                            Button {
                                                isShowingSajdahGuideSheet = true
                                            } label: {
                                                Label("Sajdah al-Tilawah Du'a", systemImage: "hands.sparkles")
                                            }
                                        }
                                }
                            }

                            if quranManager.showTransliteration && !ayah.transliterationText.isEmpty {
                                Text(ayah.transliterationText)
                                    .font(.system(size: CGFloat(quranManager.translationFontSize)).italic())
                                    .foregroundStyle(accent.opacity(0.92))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .lineSpacing(3)
                            }

                            if quranManager.showTranslation {
                                Text(ayah.englishText)
                                    .font(.system(size: CGFloat(quranManager.translationFontSize)))
                                    .foregroundStyle(secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .lineSpacing(4)
                            }
                        }
                        .padding(16)
                        .background(
                            (isCurrentlyReciting || (isTafsirVisible && activeTafsirSurah == surah.number && activeTafsirAyah == ayah.number))
                                ? accent.opacity(isDark ? 0.16 : 0.12)
                                : card,
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(
                                    (isCurrentlyReciting || (isTafsirVisible && activeTafsirSurah == surah.number && activeTafsirAyah == ayah.number))
                                        ? accent
                                        : border,
                                    lineWidth: (isCurrentlyReciting || (isTafsirVisible && activeTafsirSurah == surah.number && activeTafsirAyah == ayah.number)) ? 1.5 : 1
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .onTapGesture {
                            if isTafsirVisible {
                                tafsirSelectedSurah = surah.number
                                tafsirSelectedAyah = ayah.number
                            }
                            handleReaderCanvasTap()
                        }
                        .contextMenu {
                            Button {
                                withAnimation(.snappy(duration: 0.25)) {
                                    audioManager.play(
                                        surahNumber: surah.number,
                                        startAyah: ayah.number,
                                        englishName: surah.englishName,
                                        arabicName: surah.arabicName
                                    )
                                }
                            } label: {
                                Label("Play from Ayah \(ayah.number)", systemImage: "play.fill")
                            }

                            Button {
                                quranManager.toggleBookmark(surahNumber: surah.number, ayahNumber: ayah.number)
                            } label: {
                                Label(
                                    isMarked ? "Remove Bookmark" : "Bookmark Ayah \(ayah.number)",
                                    systemImage: isMarked ? "bookmark.fill" : "bookmark"
                                )
                            }

                            Button {
                                let frac = Double(ayah.number) / Double(max(1, surah.ayahCount))
                                currentVisibleAyah = ayah.number
                                scrollFractionForUI = frac
                                quranManager.updateLastRead(
                                    surahNumber: surah.number,
                                    ayahNumber: ayah.number,
                                    scrollFraction: frac
                                )
                            } label: {
                                Label("Mark as Last Read", systemImage: "book.fill")
                            }
                        }
                        .id(ayah.number)
                        .onAppear {
                            currentVisibleAyah = ayah.number
                            scrollFractionForUI = Double(ayah.number) / Double(max(1, surah.ayahCount))
                            if let prev = lastTrackedReaderPage, prev != ayah.page {
                                quranManager.recordReaderPageTransition(to: ayah.page)
                            }
                            lastTrackedReaderPage = ayah.page
                        }
                    }

                    HStack(spacing: 12) {
                        if currentSurahNumber > 1 {
                            Button {
                                switchToSurah(currentSurahNumber - 1, startAyah: 1, keepAutoScroll: false)
                            } label: {
                                Label("Previous Surah", systemImage: "chevron.left")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }

                        if currentSurahNumber < 114 {
                            Button {
                                switchToSurah(currentSurahNumber + 1, startAyah: 1, keepAutoScroll: false)
                            } label: {
                                Label("Next Surah", systemImage: "chevron.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 130)
                .background(DisableStatusBarScrollToTop())
            }
            .onAppear {
                if let target = jumpTargetAyah, target > 1 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        proxy.scrollTo(target, anchor: .top)
                    }
                }
            }
            .onChange(of: isAutoScrollMode) { _, active in
                if active {
                    startVerseCardAutoScroll(proxy: proxy, totalAyahs: surah.ayahCount)
                } else {
                    stopVerseCardAutoScroll()
                }
            }
            .onChange(of: isAutoScrollPaused) { _, paused in
                if isAutoScrollMode && !paused {
                    startVerseCardAutoScroll(proxy: proxy, totalAyahs: surah.ayahCount)
                } else {
                    stopVerseCardAutoScroll()
                }
            }
            .onChange(of: audioManager.currentPlayingAyah) { _, playingAyah in
                guard audioManager.isPlaying,
                      let playingSurah = audioManager.currentSurahNumber,
                      let playingAyah else { return }
                if playingSurah != currentSurahNumber {
                    switchToSurah(playingSurah, startAyah: playingAyah, keepAutoScroll: false)
                } else {
                    withAnimation(.easeInOut(duration: 0.45)) {
                        proxy.scrollTo(playingAyah, anchor: .center)
                    }
                }
            }
        }
    }

    private func startVerseCardAutoScroll(proxy: ScrollViewProxy, totalAyahs: Int) {
        stopVerseCardAutoScroll()
        verseAutoScrollTask = Task {
            while !Task.isCancelled && isAutoScrollMode && !isAutoScrollPaused {
                let secondsPerAyah = max(1.2, (quranManager.minutesPerJuz / 30.0) * 4.5)
                try? await Task.sleep(nanoseconds: UInt64(secondsPerAyah * 1_000_000_000))
                guard !Task.isCancelled && isAutoScrollMode && !isAutoScrollPaused else { break }
                if currentVisibleAyah < totalAyahs {
                    let next = currentVisibleAyah + 1
                    currentVisibleAyah = next
                    withAnimation(.easeInOut(duration: 0.7)) {
                        proxy.scrollTo(next, anchor: .top)
                    }
                } else if currentSurahNumber < 114 {
                    switchToSurah(currentSurahNumber + 1, startAyah: 1, keepAutoScroll: true)
                    break
                } else {
                    isAutoScrollPaused = true
                    break
                }
            }
        }
    }

    private func stopVerseCardAutoScroll() {
        verseAutoScrollTask?.cancel()
        verseAutoScrollTask = nil
    }

    // MARK: - Bottom Action Bar (Screen 1)

    private func standardBottomToolbar(
        isDark: Bool,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let isThisSurahPlaying = audioManager.currentSurahNumber == currentSurahNumber && audioManager.isPlaying
        let sharePayload: String = {
            if let s = surah, let a = currentAyahModel {
                return "\(a.uthmaniText)\n\n\"\(a.englishText)\"\n— Quran \(s.englishName) \(s.number):\(a.number)"
            }
            return "Holy Quran"
        }()

        return HStack(spacing: 0) {
            toolbarIconButton(
                icon: isThisSurahPlaying ? "pause.fill" : "play.fill",
                title: isThisSurahPlaying ? "Pause" : "Play",
                isActive: isThisSurahPlaying,
                accent: accent,
                primaryText: primaryText
            ) {
                if !isThisSurahPlaying && isAutoScrollMode {
                    isAutoScrollMode = false
                    isAutoScrollPaused = false
                }
                audioManager.play(
                    surahNumber: currentSurahNumber,
                    startAyah: currentVisibleAyah,
                    englishName: surah?.englishName,
                    arabicName: surah?.arabicName
                )
            }

            toolbarIconButton(
                icon: quranManager.isBookmarked(surahNumber: currentSurahNumber, ayahNumber: currentVisibleAyah) ? "star.fill" : "star",
                title: "Bookmarks",
                isActive: quranManager.isBookmarked(surahNumber: currentSurahNumber, ayahNumber: currentVisibleAyah),
                accent: Color(red: 0.95, green: 0.76, blue: 0.25),
                primaryText: primaryText
            ) {
                isShowingBookmarksSheet = true
            }

            toolbarIconButton(
                icon: "chevron.down.2",
                title: "Auto Scroll",
                isActive: isAutoScrollMode,
                accent: accent,
                primaryText: primaryText
            ) {
                withAnimation(.snappy(duration: 0.24)) {
                    isAutoScrollMode = true
                    isAutoScrollPaused = false
                }
            }

            ShareLink(item: sharePayload) {
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(primaryText.opacity(0.10))
                            .frame(width: 36, height: 36)
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(primaryText)
                    }
                    Text("Share")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(secondaryText)
                }
                .frame(maxWidth: .infinity)
            }

            Menu {
                ForEach(QuranTranslationDisplayMode.allCases) { mode in
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            quranManager.translationDisplayMode = mode
                        }
                    } label: {
                        if quranManager.translationDisplayMode == mode {
                            Label(mode.displayName, systemImage: "checkmark")
                        } else {
                            Text(mode.displayName)
                        }
                    }
                }
            } label: {
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(quranManager.translationDisplayMode.isEnabled ? accent : primaryText.opacity(0.10))
                            .frame(width: 36, height: 36)
                        Image(systemName: "text.bubble.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(quranManager.translationDisplayMode.isEnabled ? .black : primaryText)
                    }
                    Text("Translation")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(quranManager.translationDisplayMode.isEnabled ? accent : primaryText.opacity(0.75))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }

            toolbarIconButton(
                icon: "ellipsis",
                title: "More",
                isActive: false,
                accent: accent,
                primaryText: primaryText
            ) {
                isShowingMoreSettingsSheet = true
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(isDark ? Color(white: 0.11).opacity(0.96) : Color.white.opacity(0.96))
        .overlay(alignment: .top) {
            Rectangle().fill(border).frame(height: 0.5)
        }
    }

    private func toolbarIconButton(
        icon: String,
        title: String,
        isActive: Bool,
        accent: Color,
        primaryText: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(isActive ? accent : primaryText.opacity(0.10))
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(isActive ? .black : primaryText)
                }
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isActive ? accent : primaryText.opacity(0.75))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Floating Auto-Scroll Speed Control Pill (1-by-1 Fine Control + Large Hit Targets)

    private func autoScrollControlPill(accent: Color) -> some View {
        HStack(spacing: 10) {
            Button {
                isAutoScrollPaused.toggle()
            } label: {
                Image(systemName: isAutoScrollPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.14), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            // Slower (-) Button — full 44x44 tap target, steps by 1
            Button {
                quranManager.minutesPerJuz = min(120, round(quranManager.minutesPerJuz) + 1)
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.12), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: quranManager.minutesPerJuz)

            // Current Pace Pill (Tap for 1-by-1 custom picker & slider)
            Button {
                isShowingPaceSheet = true
            } label: {
                Text("\(Int(round(quranManager.minutesPerJuz))) min/juz")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(accent)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            // Faster (+) Button — full 44x44 tap target, steps by 1
            Button {
                quranManager.minutesPerJuz = max(5, round(quranManager.minutesPerJuz) - 1)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.12), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.snappy(duration: 0.24)) {
                    isAutoScrollMode = false
                    isAutoScrollPaused = false
                }
            } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.14), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(white: 0.10).opacity(0.95), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
    }

    // MARK: - Helper Navigation

    private func switchToSurah(_ newSurah: Int, startAyah: Int, keepAutoScroll: Bool) {
        let clampedSurah = max(1, min(114, newSurah))
        let clampedAyah = max(1, startAyah)
        currentSurahNumber = clampedSurah
        currentVisibleAyah = clampedAyah
        anchorSurahNumber = clampedSurah
        anchorAyahNumber = clampedAyah
        initialScrollFraction = 0
        scrollFractionForUI = 0
        jumpTargetAyah = clampedAyah > 1 ? clampedAyah : nil
        tafsirSelectedSurah = nil
        tafsirSelectedAyah = nil
        navigationToken += 1
        if !keepAutoScroll {
            isAutoScrollMode = false
            isAutoScrollPaused = false
        }
        quranManager.updateLastRead(surahNumber: clampedSurah, ayahNumber: clampedAyah, scrollFraction: 0)
    }

    // MARK: - Reader Sheets

    private var readerBookmarksSheet: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        return NavigationStack {
            ZStack {
                bg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        Button {
                            isShowingBookmarksSheet = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                isShowingAddBookmarkAlert = true
                            }
                        } label: {
                            Label(
                                "Bookmark \(surah?.englishName ?? "Surah \(currentSurahNumber)") • Ayah \(currentVisibleAyah)",
                                systemImage: "bookmark.fill"
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        if quranManager.bookmarks.isEmpty {
                            Text("No custom bookmarks yet. Tap above to bookmark your current verse.")
                                .font(.caption)
                                .foregroundStyle(secondaryText)
                                .multilineTextAlignment(.center)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(quranManager.bookmarks) { bm in
                                let bmSurah = quranManager.surah(number: bm.surahNumber)
                                HStack {
                                    Button {
                                        isShowingBookmarksSheet = false
                                        switchToSurah(bm.surahNumber, startAyah: bm.ayahNumber, keepAutoScroll: false)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 3) {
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
                                    .buttonStyle(.plain)

                                    Button {
                                        quranManager.removeBookmark(id: bm.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(secondaryText)
                                            .padding(8)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(14)
                                .background(card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(border, lineWidth: 1)
                                )
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Bookmarks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { isShowingBookmarksSheet = false }
                }
            }
        }
    }

    private var readerQuickSettingsSheet: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        return NavigationStack {
            ZStack {
                bg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Font Size")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                    Text("\(Int(draftFontSize)) pt")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(secondaryText)
                                }
                                Spacer()
                                Text("سُورَةُ")
                                    .font(quranManager.scriptStyle.swiftUIFont(size: CGFloat(draftFontSize)))
                                    .foregroundStyle(accent)
                                    .frame(minHeight: 54)
                            }
                            Slider(
                                value: $draftFontSize,
                                in: 20...48,
                                step: 1,
                                onEditingChanged: { editing in
                                    if !editing {
                                        quranManager.fontSize = draftFontSize
                                    }
                                }
                            )
                            .tint(accent)
                        }
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))

                        VStack(spacing: 8) {
                            ForEach(QuranScriptStyle.allCases) { style in
                                let isSelected = quranManager.scriptStyle == style
                                Button {
                                    quranManager.scriptStyle = style
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(style.displayName)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(primaryText)
                                            Text(style.subtitle)
                                                .font(.caption2)
                                                .foregroundStyle(secondaryText)
                                        }
                                        Spacer()
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isSelected ? accent : secondaryText.opacity(0.35))
                                    }
                                    .padding(12)
                                    .background(
                                        isSelected ? accent.opacity(0.14) : .clear,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))

                        VStack(spacing: 12) {
                            HStack {
                                Text("Translation & Translit.")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Menu {
                                    ForEach(QuranTranslationDisplayMode.allCases) { mode in
                                        Button {
                                            quranManager.translationDisplayMode = mode
                                        } label: {
                                            if quranManager.translationDisplayMode == mode {
                                                Label(mode.displayName, systemImage: "checkmark")
                                            } else {
                                                Text(mode.displayName)
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(quranManager.translationDisplayMode.shortName)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(quranManager.translationDisplayMode.isEnabled ? accent : primaryText)
                                        Image(systemName: "chevron.down")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(secondaryText)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(primaryText.opacity(0.08), in: Capsule())
                                }
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Translation / Translit. Size")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(secondaryText)
                                    Spacer()
                                    Text("\(Int(draftTranslationFontSize)) pt")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(accent)
                                }
                                Slider(
                                    value: $draftTranslationFontSize,
                                    in: 12...28,
                                    step: 1,
                                    onEditingChanged: { editing in
                                        if !editing {
                                            quranManager.translationFontSize = draftTranslationFontSize
                                        }
                                    }
                                )
                                .tint(accent)
                            }

                            Divider().overlay(border)

                            HStack {
                                Text("Tafsir")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Menu {
                                    ForEach(QuranTafsirSource.allCases) { source in
                                        Button {
                                            withAnimation(.snappy(duration: 0.22)) {
                                                quranManager.selectedTafsir = source
                                            }
                                        } label: {
                                            if quranManager.selectedTafsir == source {
                                                Label(source.displayName, systemImage: "checkmark")
                                            } else {
                                                Text(source.displayName)
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(quranManager.selectedTafsir.shortName)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(quranManager.selectedTafsir == .none ? secondaryText : accent)
                                        Image(systemName: "chevron.down")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(secondaryText)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(primaryText.opacity(0.08), in: Capsule())
                                }
                            }

                            if quranManager.selectedTafsir != .none {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("Tafsir Text Size")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(secondaryText)
                                        Spacer()
                                        Text("\(Int(draftTafsirFontSize)) pt")
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(accent)
                                    }
                                    Slider(
                                        value: $draftTafsirFontSize,
                                        in: 14...34,
                                        step: 1,
                                        onEditingChanged: { editing in
                                            if !editing {
                                                quranManager.tafsirFontSize = draftTafsirFontSize
                                            }
                                        }
                                    )
                                    .tint(accent)
                                }
                            }

                            Divider().overlay(border)

                            Picker("Layout", selection: $quranManager.readingLayout) {
                                ForEach(QuranReadingLayout.allCases) { layout in
                                    Text(layout.displayName).tag(layout)
                                }
                            }
                            .pickerStyle(.segmented)

                            Toggle("Line Separators", isOn: $quranManager.showLineSeparators).tint(accent)
                            Toggle("Page Numbers", isOn: $quranManager.showPageNumbers).tint(accent)
                            Toggle("Hizb & Sajda Info", isOn: $quranManager.showHizbInfo).tint(accent)
                            Toggle("Keep Screen Awake", isOn: $quranManager.disableStandbyWhileReading).tint(accent)
                        }
                        .font(.subheadline)
                        .foregroundStyle(primaryText)
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))

                        Button {
                            isShowingMoreSettingsSheet = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                isShowingNowPlayingSheet = true
                            }
                        } label: {
                            HStack {
                                Label("Audio Reciter & Downloads", systemImage: "headphones")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Text(audioManager.selectedReciter.shortName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(secondaryText)
                            }
                            .padding(16)
                            .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Reader Options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { isShowingMoreSettingsSheet = false }
                }
            }
        }
    }

    private var surahQuickJumpSheet: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor
        let query = surahJumpSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = query.isEmpty ? quranManager.surahs : quranManager.surahs.filter {
            $0.englishName.lowercased().contains(query) ||
            $0.arabicName.contains(query) ||
            String($0.number) == query
        }

        return NavigationStack {
            ZStack {
                bg.ignoresSafeArea()
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(secondaryText)
                        TextField("Search surah...", text: $surahJumpSearch)
                            .font(.subheadline)
                            .foregroundStyle(primaryText)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(list) { s in
                                let isCurrent = s.number == currentSurahNumber
                                Button {
                                    surahJumpSearch = ""
                                    isShowingSurahJumpSheet = false
                                    switchToSurah(s.number, startAyah: 1, keepAutoScroll: false)
                                } label: {
                                    HStack {
                                        Text("\(s.number).")
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(isCurrent ? accent : secondaryText)
                                            .frame(width: 30, alignment: .leading)
                                        Text(s.englishName)
                                            .font(.subheadline.weight(isCurrent ? .bold : .medium))
                                            .foregroundStyle(isCurrent ? accent : primaryText)
                                        Spacer()
                                        Text(s.arabicName)
                                            .font(.subheadline)
                                            .foregroundStyle(primaryText)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        isCurrent ? accent.opacity(0.14) : card,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                    }
                }
            }
            .navigationTitle("Jump to Surah")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { isShowingSurahJumpSheet = false }
                }
            }
        }
    }

    private var juzQuickJumpSheet: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor
        let activeJuz = currentAyahModel?.juz ?? surah?.firstJuz ?? 1
        let activePage = currentAyahModel?.page ?? surah?.firstPage ?? 1

        return NavigationStack {
            ZStack {
                bg.ignoresSafeArea()

                VStack(spacing: 12) {
                    // Segmented Switcher: Juz (1–30) | Page (1–604)
                    Picker("Quick Jump", selection: $quickJumpTab) {
                        Text("Juz (1–30)").tag(0)
                        Text("Page (1–604)").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    if quickJumpTab == 0 {
                        ScrollView {
                            LazyVStack(spacing: 6) {
                                ForEach(quranManager.juzEntries) { entry in
                                    let isCurrent = entry.juzNumber == activeJuz
                                    Button {
                                        isShowingJuzJumpSheet = false
                                        switchToSurah(
                                            entry.startSurahNumber,
                                            startAyah: entry.startAyahNumber,
                                            keepAutoScroll: false
                                        )
                                    } label: {
                                        HStack(spacing: 12) {
                                            Text("\(entry.juzNumber)")
                                                .font(.caption.weight(.bold).monospacedDigit())
                                                .foregroundStyle(isCurrent ? .black : accent)
                                                .frame(width: 30, height: 30)
                                                .background(isCurrent ? accent : accent.opacity(0.14), in: Circle())

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Juz \(entry.juzNumber)")
                                                    .font(.subheadline.weight(isCurrent ? .bold : .semibold))
                                                    .foregroundStyle(isCurrent ? accent : primaryText)
                                                Text("\(entry.startSurahEnglish) \(entry.startSurahNumber):\(entry.startAyahNumber) • Page \(entry.startPage)")
                                                    .font(.caption2)
                                                    .foregroundStyle(secondaryText)
                                            }

                                            Spacer()

                                            Text(QuranTextHelper.juzArabicTitle(for: entry.juzNumber))
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(primaryText)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .background(
                                            isCurrent ? accent.opacity(0.14) : card,
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                // Direct Page Input (1–604)
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Jump to Mushaf Page (1–604)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(secondaryText)

                                    HStack(spacing: 10) {
                                        TextField("Page number (1–604)", text: $quickJumpPageText)
                                            .keyboardType(.numberPad)
                                            .font(.headline.monospacedDigit())
                                            .foregroundStyle(primaryText)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .background(card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .stroke(border, lineWidth: 1)
                                            )

                                        Button {
                                            if let parsed = Int(quickJumpPageText.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                                jumpToMushafPage(parsed)
                                            }
                                        } label: {
                                            Text("Go")
                                                .font(.subheadline.weight(.bold))
                                                .foregroundStyle(.black)
                                                .padding(.horizontal, 20)
                                                .padding(.vertical, 11)
                                                .background(accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    // Quick Relative Page Steps
                                    HStack(spacing: 8) {
                                        ForEach([-4, -1, 1, 4, 20], id: \.self) { delta in
                                            let target = max(1, min(QuranManager.totalMushafPages, activePage + delta))
                                            Button {
                                                jumpToMushafPage(target)
                                            } label: {
                                                Text(delta > 0 ? "+\(delta)p" : "\(delta)p")
                                                    .font(.caption.weight(.bold).monospacedDigit())
                                                    .foregroundStyle(primaryText)
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 8)
                                                    .background(card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                            .stroke(border, lineWidth: 1)
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }

                                // Quick-Pick Pages Grid (Juz starting pages + milestones)
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Juz Starting Pages")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(secondaryText)

                                    let gridCols = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)
                                    LazyVGrid(columns: gridCols, spacing: 8) {
                                        ForEach(quranManager.juzEntries) { entry in
                                            let isCurrentPage = entry.startPage == activePage
                                            Button {
                                                jumpToMushafPage(entry.startPage)
                                            } label: {
                                                VStack(spacing: 1) {
                                                    Text("p.\(entry.startPage)")
                                                        .font(.caption.weight(.bold).monospacedDigit())
                                                        .foregroundStyle(isCurrentPage ? .black : primaryText)
                                                    Text("J\(entry.juzNumber)")
                                                        .font(.system(size: 9, weight: .semibold))
                                                        .foregroundStyle(isCurrentPage ? .black.opacity(0.75) : secondaryText)
                                                }
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 8)
                                                .background(
                                                    isCurrentPage ? accent : card,
                                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                )
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .stroke(isCurrentPage ? .clear : border, lineWidth: 1)
                                                )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                        }
                    }
                }
            }
            .navigationTitle(quickJumpTab == 0 ? "Jump to Juz" : "Jump to Page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { isShowingJuzJumpSheet = false }
                }
            }
        }
    }

    private func applyTranslationVisibility(_ show: Bool) {
        if show {
            switch quranManager.translationDisplayMode {
            case .none:
                quranManager.translationDisplayMode = .translationOnly
            case .transliterationOnly:
                quranManager.translationDisplayMode = .both
            case .translationOnly, .both:
                break
            }
        } else {
            switch quranManager.translationDisplayMode {
            case .both:
                quranManager.translationDisplayMode = .transliterationOnly
            case .translationOnly:
                quranManager.translationDisplayMode = .none
            case .none, .transliterationOnly:
                break
            }
        }
    }

    private var readerTypographySheet: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor
        let activeScale = ReaderArabicFontScale(rawValue: arabicFontScaleRaw) ?? .m

        return ZStack {
            bg.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Reader Typography")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(primaryText)
                    Spacer()
                    Button {
                        isShowingTypographySheet = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(secondaryText)
                            .frame(width: 28, height: 28)
                            .background(card, in: Circle())
                            .overlay(Circle().stroke(border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                // Arabic Text Size (S / M / L / XL)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Arabic Text Size")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(primaryText)
                        Spacer()
                        Text("\(Int(activeScale.pointSize)) pt")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(accent)
                    }

                    HStack(spacing: 8) {
                        ForEach(ReaderArabicFontScale.allCases) { scale in
                            let isSelected = scale == activeScale
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    arabicFontScaleRaw = scale.rawValue
                                    quranManager.fontSize = scale.pointSize
                                    draftFontSize = scale.pointSize
                                }
                            } label: {
                                Text(scale.rawValue)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(isSelected ? .black : primaryText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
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
                }

                // Show English Translation Toggle
                Toggle(isOn: $showEnglishTranslation) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show English Translation")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(primaryText)
                        Text("Hide for clean, continuous Arabic Mushaf script")
                            .font(.caption2)
                            .foregroundStyle(secondaryText)
                    }
                }
                .tint(accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(border, lineWidth: 1)
                )

                Spacer(minLength: 0)
            }
            .padding(20)
        }
    }

    private func jumpToMushafPage(_ pageNumber: Int) {
        let clamped = max(1, min(QuranManager.totalMushafPages, pageNumber))
        guard let dest = quranManager.firstAyah(onPage: clamped) else { return }
        isShowingJuzJumpSheet = false
        switchToSurah(dest.surahNumber, startAyah: dest.ayahNumber, keepAutoScroll: false)
    }

    private var customScrollPaceSheet: some View {
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        return NavigationStack {
            ZStack {
                bg.ignoresSafeArea()
                VStack(spacing: 18) {
                    VStack(spacing: 4) {
                        Text("\(Int(round(quranManager.minutesPerJuz))) min/juz")
                            .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(accent)
                        Text("Lower minutes = faster scrolling • Higher = slower")
                            .font(.caption)
                            .foregroundStyle(secondaryText)
                    }

                    // Smooth 1-by-1 Slider (5...120)
                    Slider(value: $quranManager.minutesPerJuz, in: 5...120, step: 1)
                        .tint(accent)
                        .padding(.horizontal, 8)

                    // Direct 1-by-1 Fine Stepper Buttons
                    HStack(spacing: 16) {
                        Button {
                            quranManager.minutesPerJuz = min(120, round(quranManager.minutesPerJuz) + 1)
                        } label: {
                            Label("Slower (+1m)", systemImage: "minus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(primaryText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            quranManager.minutesPerJuz = max(5, round(quranManager.minutesPerJuz) - 1)
                        } label: {
                            Label("Faster (-1m)", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()
                }
                .padding(20)
            }
            .navigationTitle("Auto-Scroll Speed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { isShowingPaceSheet = false }
                }
            }
        }
    }

    // MARK: - 3-Second Auto-Hide Audio Player Controls

    private func handleReaderCanvasTap() {
        guard audioManager.currentSurahNumber != nil, !isAutoScrollMode else { return }
        if isAudioPlayerBarVisible {
            cancelAudioBarAutoHide()
            withAnimation(.easeInOut(duration: 0.24)) {
                isAudioPlayerBarVisible = false
            }
        } else {
            revealAudioBarAndScheduleHide()
        }
    }

    private func revealAudioBarAndScheduleHide() {
        withAnimation(.snappy(duration: 0.24)) {
            isAudioPlayerBarVisible = true
        }
        scheduleAudioBarAutoHide()
    }

    private func scheduleAudioBarAutoHide() {
        cancelAudioBarAutoHide()
        guard audioManager.currentSurahNumber != nil,
              !isShowingAudioConfigSheet,
              !isShowingBookmarksSheet,
              !isShowingMoreSettingsSheet,
              !isShowingSurahJumpSheet,
              !isShowingJuzJumpSheet,
              !isScrubbingAudio else { return }

        audioBarAutoHideTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard audioManager.currentSurahNumber != nil,
                      !isShowingAudioConfigSheet,
                      !isShowingBookmarksSheet,
                      !isShowingMoreSettingsSheet,
                      !isShowingSurahJumpSheet,
                      !isShowingJuzJumpSheet,
                      !isScrubbingAudio else { return }
                withAnimation(.easeInOut(duration: 0.28)) {
                    isAudioPlayerBarVisible = false
                }
            }
        }
    }

    private func cancelAudioBarAutoHide() {
        audioBarAutoHideTask?.cancel()
        audioBarAutoHideTask = nil
    }

    // MARK: - Sleek Auto-Hiding Reader Audio Player Dock (Screen 2: Config, Scrubber, Play/Pause, 1x/1.5x/2x, Repeat)

    private func readerAudioPlayerDock(
        isDark: Bool,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let activeSurahNum = audioManager.currentSurahNumber ?? currentSurahNumber
        let activeAyahNum = audioManager.currentPlayingAyah ?? currentVisibleAyah
        let totalDur = max(1, audioManager.duration)
        let displayedTime = isScrubbingAudio ? draftAudioScrubTime : audioManager.currentTime
        let remaining = max(0, audioManager.duration - displayedTime)
        let isBookmarkedNow = quranManager.isBookmarked(surahNumber: currentSurahNumber, ayahNumber: currentVisibleAyah)

        return VStack(spacing: 10) {
            // Row 1: Config Gear | Reciter & Live Reference | Stop/Close
            HStack(spacing: 12) {
                Button {
                    cancelAudioBarAutoHide()
                    isShowingAudioConfigSheet = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(primaryText)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Audio Configuration")

                Spacer()

                Button {
                    cancelAudioBarAutoHide()
                    isShowingAudioConfigSheet = true
                } label: {
                    Text("\(audioManager.selectedReciter.shortName) (\(activeSurahNum):\(activeAyahNum))")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(primaryText)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    cancelAudioBarAutoHide()
                    audioManager.stop()
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(primaryText.opacity(0.85))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop Audio")
            }

            // Row 2: Elapsed Time — Scrubber — Remaining Time
            HStack(spacing: 10) {
                Text(QuranAudioManager.formatTime(displayedTime))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(secondaryText)
                    .frame(width: 44, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { min(displayedTime, totalDur) },
                        set: { newVal in
                            draftAudioScrubTime = newVal
                        }
                    ),
                    in: 0...totalDur,
                    onEditingChanged: { editing in
                        isScrubbingAudio = editing
                        if editing {
                            cancelAudioBarAutoHide()
                            draftAudioScrubTime = audioManager.currentTime
                        } else {
                            audioManager.seek(to: draftAudioScrubTime)
                            scheduleAudioBarAutoHide()
                        }
                    }
                )
                .tint(accent)

                Text("-\(QuranAudioManager.formatTime(remaining))")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(secondaryText)
                    .frame(width: 48, alignment: .trailing)
            }

            // Row 3: Bookmark | Translation | Big Play/Pause | 1x/1.5x/2x Speed | Repeat
            HStack {
                // Bookmark
                Button {
                    cancelAudioBarAutoHide()
                    isShowingBookmarksSheet = true
                } label: {
                    Image(systemName: isBookmarkedNow ? "star.fill" : "star")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isBookmarkedNow ? Color(red: 0.96, green: 0.80, blue: 0.30) : primaryText.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                // 4-Mode Translation & Transliteration Menu
                Menu {
                    ForEach(QuranTranslationDisplayMode.allCases) { mode in
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                quranManager.translationDisplayMode = mode
                            }
                            scheduleAudioBarAutoHide()
                        } label: {
                            if quranManager.translationDisplayMode == mode {
                                Label(mode.displayName, systemImage: "checkmark")
                            } else {
                                Text(mode.displayName)
                            }
                        }
                    }
                } label: {
                    Image(systemName: quranManager.translationDisplayMode.isEnabled ? "text.bubble.fill" : "text.bubble")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(quranManager.translationDisplayMode.isEnabled ? accent : secondaryText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }

                Spacer()

                // Big Centered Play / Pause Circle
                Button {
                    audioManager.togglePlayPause()
                    scheduleAudioBarAutoHide()
                } label: {
                    ZStack {
                        Circle()
                            .fill(isDark ? Color.white : primaryText)
                            .frame(width: 50, height: 50)
                        if audioManager.isBuffering {
                            ProgressView()
                                .tint(accent)
                        } else {
                            Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(accent)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                // Speed Button (cycles 1x -> 1.5x -> 2x -> 1x, matching Screen 2!)
                Button {
                    audioManager.cyclePlaybackRate()
                    scheduleAudioBarAutoHide()
                } label: {
                    Text(audioManager.formattedPlaybackRate)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(abs(audioManager.playbackRate - 1.0) > 0.01 ? accent : primaryText)
                        .frame(width: 46, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .light), trigger: audioManager.playbackRate)

                Spacer()

                // Repeat Mode Button (Off -> Repeat Ayah -> Repeat Surah)
                Button {
                    audioManager.cycleRepeatMode()
                    scheduleAudioBarAutoHide()
                } label: {
                    Image(systemName: audioManager.repeatMode.iconName)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(audioManager.repeatMode == .off ? secondaryText : accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .light), trigger: audioManager.repeatMode)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(isDark ? Color(white: 0.08).opacity(0.97) : Color.white.opacity(0.97))
        .overlay(alignment: .top) {
            Rectangle().fill(border).frame(height: 0.5)
        }
        .shadow(color: .black.opacity(0.35), radius: 14, y: -4)
    }

    // MARK: - Audio Configuration Sheet (Screens 3 & 4: Reciter, Translation, Volume & AirPlay, Playback Speed, Repeat)

    private var readerAudioConfigSheet: some View {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        let bg = themeManager.backgroundColor(systemScheme: systemScheme)
        let card = themeManager.cardSurfaceColor(systemScheme: systemScheme)
        let primaryText = themeManager.primaryTextColor(systemScheme: systemScheme)
        let secondaryText = themeManager.secondaryTextColor(systemScheme: systemScheme)
        let border = themeManager.subtleBorderColor(systemScheme: systemScheme)
        let accent = themeManager.accentColor

        return NavigationStack {
            ZStack {
                bg.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        // Card 1: Reciter & Translation Dropdowns (Screen 3)
                        VStack(spacing: 12) {
                            HStack {
                                Text("Reciter")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Menu {
                                    ForEach(QuranReciter.allCases) { reciter in
                                        Button {
                                            audioManager.switchReciter(reciter)
                                        } label: {
                                            HStack {
                                                Text(reciter.displayName)
                                                if audioManager.selectedReciter == reciter {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(audioManager.selectedReciter.displayName)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(primaryText)
                                            .lineLimit(1)
                                        Image(systemName: "chevron.down")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(secondaryText)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(primaryText.opacity(0.08), in: Capsule())
                                }
                            }

                            Divider().overlay(border)

                            HStack {
                                Text("Translation")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Menu {
                                    ForEach(QuranTranslationDisplayMode.allCases) { mode in
                                        Button {
                                            quranManager.translationDisplayMode = mode
                                        } label: {
                                            if quranManager.translationDisplayMode == mode {
                                                Label(mode.displayName, systemImage: "checkmark")
                                            } else {
                                                Text(mode.displayName)
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(quranManager.translationDisplayMode.shortName)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(quranManager.translationDisplayMode.isEnabled ? accent : primaryText)
                                        Image(systemName: "chevron.down")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(secondaryText)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(primaryText.opacity(0.08), in: Capsule())
                                }
                            }

                            Divider().overlay(border)

                            HStack {
                                Text("Tafsir")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Menu {
                                    ForEach(QuranTafsirSource.allCases) { source in
                                        Button {
                                            quranManager.selectedTafsir = source
                                        } label: {
                                            if quranManager.selectedTafsir == source {
                                                Label(source.displayName, systemImage: "checkmark")
                                            } else {
                                                Text(source.displayName)
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(quranManager.selectedTafsir.shortName)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(quranManager.selectedTafsir == .none ? primaryText : accent)
                                        Image(systemName: "chevron.down")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(secondaryText)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(primaryText.opacity(0.08), in: Capsule())
                                }
                            }
                        }
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))

                        // Card 2: Volume & AirPlay (Screen 3)
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Volume & AirPlay")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Text("\(Int(round(audioManager.volume * 100)))%")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(accent)
                                AirPlayRoutePickerButton(tintColor: UIColor(accent))
                                    .frame(width: 28, height: 28)
                            }

                            HStack(spacing: 10) {
                                Image(systemName: audioManager.volume < 0.05 ? "speaker.slash.fill" : "speaker.wave.1.fill")
                                    .font(.caption)
                                    .foregroundStyle(secondaryText)
                                Slider(
                                    value: Binding(
                                        get: { Double(audioManager.volume) },
                                        set: { audioManager.volume = Float($0) }
                                    ),
                                    in: 0.0...1.0
                                )
                                .tint(accent)
                                Image(systemName: "speaker.wave.3.fill")
                                    .font(.caption)
                                    .foregroundStyle(secondaryText)
                            }
                        }
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))

                        // Card 3: Playback Speed (Screen 4: Slider + -/+ buttons + quick 1x / 1.5x / 2x presets)
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Playback Speed")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                    Text("Set the playback speed of the Quran audio")
                                        .font(.caption2)
                                        .foregroundStyle(secondaryText)
                                }
                                Spacer()
                                Text(String(format: "%.2gx", audioManager.playbackRate))
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(accent)
                            }

                            HStack(spacing: 10) {
                                Slider(
                                    value: Binding(
                                        get: { Double(audioManager.playbackRate) },
                                        set: { audioManager.playbackRate = Float($0) }
                                    ),
                                    in: 0.5...2.0,
                                    step: 0.25
                                )
                                .tint(accent)

                                HStack(spacing: 4) {
                                    Button {
                                        audioManager.playbackRate = max(0.5, audioManager.playbackRate - 0.25)
                                    } label: {
                                        Image(systemName: "minus")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(primaryText)
                                            .frame(width: 36, height: 34)
                                            .background(primaryText.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        audioManager.playbackRate = min(2.0, audioManager.playbackRate + 0.25)
                                    } label: {
                                        Image(systemName: "plus")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(primaryText)
                                            .frame(width: 36, height: 34)
                                            .background(primaryText.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            HStack(spacing: 8) {
                                ForEach([Float(1.0), Float(1.5), Float(2.0)], id: \.self) { preset in
                                    let selected = abs(audioManager.playbackRate - preset) < 0.01
                                    Button {
                                        audioManager.playbackRate = preset
                                    } label: {
                                        Text(preset == 1.5 ? "1.5x" : "\(Int(preset))x")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(selected ? .black : primaryText)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 7)
                                            .background(
                                                selected ? accent : primaryText.opacity(0.07),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))

                        // Card 4: Repeat Mode & Playback Controls
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Repeat Mode")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(primaryText)

                            Picker("Repeat Mode", selection: $audioManager.repeatMode) {
                                ForEach(QuranAudioRepeatMode.allCases) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)

                            Divider().overlay(border)

                            Toggle("Background Audio", isOn: $audioManager.backgroundAudioEnabled)
                                .tint(accent)
                            Toggle("Keep Screen Awake", isOn: $quranManager.disableStandbyWhileReading)
                                .tint(accent)

                            Divider().overlay(border)

                            // Quick Surah Navigation + Full Player Shortcut
                            HStack(spacing: 10) {
                                Button {
                                    audioManager.playPreviousSurah()
                                } label: {
                                    Label("Prev Surah", systemImage: "backward.end.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(primaryText.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    audioManager.playNextSurah()
                                } label: {
                                    Label("Next Surah", systemImage: "forward.end.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(primaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(primaryText.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(primaryText)
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 1))
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Audio Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Default") {
                        audioManager.resetAudioSettingsToDefault()
                    }
                    .foregroundStyle(accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingAudioConfigSheet = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(primaryText)
                    }
                }
            }
        }
        .preferredColorScheme(isDark ? .dark : .light)
    }

    // MARK: - Draggable Split-Pane Tafsir Viewer (Screens 2–4: Drag Up/Down to Resize)

    private func tafsirSplitPane(
        availableHeight: CGFloat,
        panelHeight: CGFloat,
        isDark: Bool,
        bg: Color,
        primaryText: Color,
        secondaryText: Color,
        border: Color,
        accent: Color
    ) -> some View {
        let source = quranManager.selectedTafsir
        let tSurah = activeTafsirSurah
        let tAyah = activeTafsirAyah
        let text = quranManager.tafsirText(for: tSurah, ayahNumber: tAyah, source: source)
        let isLoading = quranManager.isLoadingTafsir(surahNumber: tSurah, ayahNumber: tAyah, source: source)
        let surahMaxAyah = quranManager.surah(number: tSurah)?.ayahCount ?? 1
        let bottomClearance: CGFloat = isAutoScrollMode
            ? 84
            : (audioManager.currentSurahNumber != nil ? (isAudioPlayerBarVisible ? 162 : 24) : 78)

        return VStack(spacing: 0) {
            // Draggable Divider Bar (Matching Screens 2–4: Hairline + Wave Handle + Tafsir Pill Badge)
            HStack(spacing: 8) {
                // Compact Prev / Ayah Ref / Next Stepper
                HStack(spacing: 2) {
                    Button {
                        stepTafsirAyah(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(tAyah > 1 ? secondaryText : secondaryText.opacity(0.3))
                            .frame(width: 22, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(tAyah <= 1)

                    Text("\(tSurah):\(tAyah)")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(secondaryText)

                    Button {
                        stepTafsirAyah(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(tAyah < surahMaxAyah ? secondaryText : secondaryText.opacity(0.3))
                            .frame(width: 22, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(tAyah >= surahMaxAyah)
                }

                Rectangle()
                    .fill(isDark ? Color.white.opacity(0.28) : Color.black.opacity(0.20))
                    .frame(height: 0.75)

                TafsirWaveHandle(color: isDark ? Color.white.opacity(0.75) : Color.black.opacity(0.55))

                Rectangle()
                    .fill(isDark ? Color.white.opacity(0.28) : Color.black.opacity(0.20))
                    .frame(height: 0.75)

                // Right-Aligned Tafsir Pill Badge (e.g. "الميسر") — Tap to switch Tafsir or Hide!
                Menu {
                    ForEach(QuranTafsirSource.allCases) { option in
                        Button {
                            withAnimation(.snappy(duration: 0.22)) {
                                quranManager.selectedTafsir = option
                            }
                        } label: {
                            if quranManager.selectedTafsir == option {
                                Label(option.displayName, systemImage: "checkmark")
                            } else {
                                Text(option.displayName)
                            }
                        }
                    }
                } label: {
                    Text(source.badgeTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(primaryText.opacity(0.92))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 3)
                        .background(
                            isDark ? Color(white: 0.14) : Color.black.opacity(0.06),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .stroke(isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.28), lineWidth: 1)
                        )
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(bg)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { value in
                        if dragStartTafsirFraction == nil {
                            dragStartTafsirFraction = draftTafsirFraction
                        }
                        let baseFrac = dragStartTafsirFraction ?? draftTafsirFraction
                        // Dragging UP (negative height) expands Tafsir; dragging DOWN shrinks it!
                        let deltaFraction = Double(-value.translation.height / max(240, availableHeight))
                        draftTafsirFraction = min(0.72, max(0.16, baseFrac + deltaFraction))
                    }
                    .onEnded { _ in
                        dragStartTafsirFraction = nil
                        quranManager.tafsirPanelFraction = draftTafsirFraction
                    }
            )

            // Scrollable Tafsir Commentary Body
            ScrollView(showsIndicators: true) {
                VStack(alignment: source.isRTL ? .trailing : .leading, spacing: 10) {
                    if let text, !text.isEmpty {
                        Text(text)
                            .font(.system(size: CGFloat(quranManager.tafsirFontSize), weight: .regular))
                            .foregroundStyle(primaryText.opacity(0.95))
                            .multilineTextAlignment(source.isRTL ? .trailing : .leading)
                            .lineSpacing(8)
                            .frame(maxWidth: .infinity, alignment: source.isRTL ? .trailing : .leading)
                            .environment(\.layoutDirection, source.isRTL ? .rightToLeft : .leftToRight)
                    } else if isLoading {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(accent)
                            Text("Loading \(source.shortName)...")
                                .font(.subheadline)
                                .foregroundStyle(secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else if let err = quranManager.tafsirErrorMessage {
                        VStack(spacing: 10) {
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(secondaryText)
                                .multilineTextAlignment(.center)
                            Button {
                                quranManager.ensureTafsirLoaded(
                                    surahNumber: tSurah,
                                    ayahNumber: tAyah,
                                    source: source,
                                    forceReload: true
                                )
                            } label: {
                                Label("Retry", systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 7)
                                    .background(accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                    } else {
                        Text("No commentary available for \(tSurah):\(tAyah).")
                            .font(.caption)
                            .foregroundStyle(secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, bottomClearance)
                .background(DisableStatusBarScrollToTop())
            }
            .id("tafsir-scroll-\(source.rawValue)-\(tSurah)-\(tAyah)")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(bg)
        }
        .frame(height: panelHeight)
        .background(bg)
    }

    private func stepTafsirAyah(by delta: Int) {
        let targetSurah = activeTafsirSurah
        let maxAyah = quranManager.surah(number: targetSurah)?.ayahCount ?? 1
        let nextAyah = max(1, min(maxAyah, activeTafsirAyah + delta))
        tafsirSelectedSurah = targetSurah
        tafsirSelectedAyah = nextAyah
    }
}
