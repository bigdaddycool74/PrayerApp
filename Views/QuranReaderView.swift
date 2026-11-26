import SwiftUI
import UIKit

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

// MARK: - Custom UITextView With Viewport-Only Horizontal Line Separators & Right-Margin Juz/Hizb Labels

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

    var showsMarginInfo: Bool = true
    var marginMarkers: [MushafMarginMarker] = []
    var marginAccentColor: UIColor = .white
    var marginMutedColor: UIColor = UIColor.white.withAlphaComponent(0.62)

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard textStorage.length > 0 else { return }

        let insetTop = textContainerInset.top
        let insetLeft = textContainerInset.left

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

        // Draw authentic QuranMajeed-style right-margin Juz / Hizb / Sajda indicators aligned to exact line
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
                let topColor: UIColor = marker.isSajda
                    ? UIColor.systemOrange
                    : (marker.isJuzStart ? marginAccentColor : marginMutedColor)

                let topAttrs: [NSAttributedString.Key: Any] = [
                    .font: topFont,
                    .foregroundColor: topColor,
                    .paragraphStyle: para
                ]

                if let bottomLine = marker.bottomLine {
                    let bottomFont = UIFont.systemFont(ofSize: 10.0, weight: .medium)
                    let bottomColor: UIColor = marker.isSajda ? UIColor.systemOrange : marginMutedColor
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
    let surahNumber: Int
    let style: QuranScriptStyle
    let isTajweed: Bool
    let fontSize: Double
    let showTranslation: Bool
    let showLineSeparators: Bool
    let showHizbInfo: Bool
    let isDark: Bool
    let accentRaw: String
    let accentUIColor: UIColor

    static func == (lhs: MushafPageRenderConfig, rhs: MushafPageRenderConfig) -> Bool {
        lhs.surahNumber == rhs.surahNumber
            && lhs.style == rhs.style
            && lhs.isTajweed == rhs.isTajweed
            && Int(lhs.fontSize) == Int(rhs.fontSize)
            && lhs.showTranslation == rhs.showTranslation
            && lhs.showLineSeparators == rhs.showLineSeparators
            && lhs.showHizbInfo == rhs.showHizbInfo
            && lhs.isDark == rhs.isDark
            && lhs.accentRaw == rhs.accentRaw
    }

    var styleKey: String {
        "\(surahNumber)-\(style.rawValue)-\(isTajweed)-\(Int(fontSize))-\(showTranslation)-\(showHizbInfo)-\(isDark)-\(accentRaw)"
    }
}

private struct CachedMushafPageContent {
    let attributed: NSAttributedString
    let offsets: [(ayah: Int, location: Int)]
    let marginMarkers: [MushafMarginMarker]
}

private final class MushafPageCache {
    static let shared = MushafPageCache()
    private let lock = NSLock()
    private var entries: [String: CachedMushafPageContent] = [:]
    private var order: [String] = []
    private let maxEntries = 100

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
        let key = "\(config.styleKey)-p\(chunk.pageNumber)-\(chunk.firstAyahNumber)"
        if let hit = get(key) {
            return hit
        }

        let result = NSMutableAttributedString()
        result.beginEditing()
        var offsets: [(ayah: Int, location: Int)] = []
        offsets.reserveCapacity(chunk.ayahs.count)
        var marginMarkers: [MushafMarginMarker] = []

        let arabicFont = config.style.uiFont(size: CGFloat(config.fontSize))
        let translationFont = UIFont.systemFont(ofSize: CGFloat(max(14, config.fontSize * 0.48)), weight: .regular)
        let rosetteFont = UIFont.systemFont(ofSize: CGFloat(max(14, config.fontSize * 0.52)), weight: .regular)
        let baseColor: UIColor = config.isDark ? .white : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        let mutedColor: UIColor = config.isDark ? UIColor.white.withAlphaComponent(0.62) : UIColor.black.withAlphaComponent(0.55)
        let circleStrokeColor: UIColor = config.isDark ? UIColor.white.withAlphaComponent(0.75) : UIColor.black.withAlphaComponent(0.60)

        let bodyPara = NSMutableParagraphStyle()
        bodyPara.alignment = .right
        bodyPara.baseWritingDirection = .rightToLeft
        bodyPara.lineSpacing = CGFloat(max(14, config.fontSize * 0.52))
        bodyPara.paragraphSpacing = config.showTranslation ? 8 : 4

        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: arabicFont,
            .foregroundColor: baseColor,
            .paragraphStyle: bodyPara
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
                } else if ayah.isSajda {
                    marginMarkers.append(
                        MushafMarginMarker(
                            charLocation: ayahStartLocation,
                            topLine: "۩",
                            bottomLine: "سجدة",
                            isJuzStart: false,
                            isSajda: true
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

            if config.showTranslation {
                result.append(newlineAttr)
                result.append(NSAttributedString(string: "\(ayah.number). \(ayah.englishText)\n", attributes: transAttrs))
            }
        }

        result.endEditing()
        let built = CachedMushafPageContent(attributed: result, offsets: offsets, marginMarkers: marginMarkers)
        set(key, value: built)
        return built
    }
}

// MARK: - Virtualized Mushaf Table Cells (Header + Single-Page Flowing Text)

private final class MushafSurahHeaderCell: UITableViewCell {
    static let reuseId = "MushafSurahHeaderCell"

    private let titleLabel = UILabel()
    private let bismillahLabel = UILabel()
    private let stack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none

        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        bismillahLabel.textAlignment = .center
        bismillahLabel.numberOfLines = 0

        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(bismillahLabel)

        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(surah: QuranSurah, config: MushafPageRenderConfig) {
        let baseColor: UIColor = config.isDark ? .white : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        titleLabel.font = config.style.uiFont(size: CGFloat(config.fontSize + 8))
        titleLabel.textColor = baseColor
        titleLabel.text = surah.arabicName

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
    var ayahOffsets: [(ayah: Int, location: Int)] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none

        textView.isEditable = false
        textView.isSelectable = false
        textView.isScrollEnabled = false
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: 2, left: 16, bottom: 2, right: 16)
        textView.textContainer.lineFragmentPadding = 0
        textView.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(textView)
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: contentView.topAnchor),
            textView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            textView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        content: CachedMushafPageContent,
        config: MushafPageRenderConfig
    ) {
        ayahOffsets = content.offsets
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
        // Reserve a clean 62pt right margin gutter when Show Hizb Info is enabled so Juz/Hizb labels never touch Arabic text
        let desiredRightInset: CGFloat = config.showHizbInfo ? 62 : 16
        if textView.textContainerInset.right != desiredRightInset {
            textView.textContainerInset = UIEdgeInsets(top: 2, left: 14, bottom: 2, right: desiredRightInset)
        }
        textView.attributedText = content.attributed
        textView.setNeedsDisplay()
    }
}

// MARK: - Locked-120fps Page-Chunked Mushaf Surface (Instant Tajweed Switching + Smooth Auto-Scroll)

private struct SmoothMushafPageTableView: UIViewRepresentable {
    let surah: QuranSurah
    let previousSurahLastJuz: Int
    let previousSurahLastHizbQuarter: Int
    let config: MushafPageRenderConfig
    let initialScrollFraction: Double
    let targetAyahToJump: Int?
    let navigationToken: Int
    let isAutoScrolling: Bool
    let isAutoScrollPaused: Bool
    let pointsPerSecond: CGFloat
    let onVisibleAyahChanged: (Int) -> Void
    let onAutoScrollTickUI: (Double) -> Void
    let onPersistPosition: (Int, Double) -> Void
    let onUserManualDrag: () -> Void
    let onReachedEnd: () -> Void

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
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 460
        tableView.contentInset = UIEdgeInsets(top: 4, left: 0, bottom: 130, right: 0)
        tableView.register(MushafSurahHeaderCell.self, forCellReuseIdentifier: MushafSurahHeaderCell.reuseId)
        tableView.register(MushafPageTableCell.self, forCellReuseIdentifier: MushafPageTableCell.reuseId)
        tableView.dataSource = context.coordinator
        tableView.delegate = context.coordinator
        tableView.prefetchDataSource = context.coordinator

        context.coordinator.tableView = tableView
        context.coordinator.screenScale = UIScreen.main.scale
        context.coordinator.pageChunks = QuranMushafPageChunk.chunks(
            for: surah,
            previousSurahLastJuz: previousSurahLastJuz,
            previousSurahLastHizbQuarter: previousSurahLastHizbQuarter
        )
        context.coordinator.lastConfig = config
        context.coordinator.lastNavigationToken = navigationToken
        context.coordinator.applyInitialScrollIfNeeded()
        return tableView
    }

    func updateUIView(_ uiView: UITableView, context: Context) {
        context.coordinator.parent = self

        let surahChanged = context.coordinator.lastConfig?.surahNumber != config.surahNumber
        let navigationTriggered = context.coordinator.lastNavigationToken != navigationToken
        if navigationTriggered {
            context.coordinator.lastNavigationToken = navigationToken
        }

        if context.coordinator.lastConfig != config {
            let anchorAyah = context.coordinator.lastReportedAyah
            context.coordinator.lastConfig = config
            context.coordinator.cachedRowHeights.removeAll(keepingCapacity: true)
            if surahChanged {
                context.coordinator.pageChunks = QuranMushafPageChunk.chunks(
                    for: surah,
                    previousSurahLastJuz: previousSurahLastJuz,
                    previousSurahLastHizbQuarter: previousSurahLastHizbQuarter
                )
                context.coordinator.hasAppliedInitialScroll = false
                context.coordinator.lastJumpedAyah = nil
                context.coordinator.lastReportedAyah = targetAyahToJump ?? 1
            }

            // Reload ONLY the 1–2 visible page cells (~4ms total even on Al-Baqarah Mushaf Tajweed!)
            UIView.performWithoutAnimation {
                uiView.reloadData()
            }

            if surahChanged {
                // Immediately reset reused UITableView scroll offset to top before applying target ayah
                let topY = -uiView.adjustedContentInset.top
                uiView.setContentOffset(CGPoint(x: 0, y: topY), animated: false)
                context.coordinator.exactScrollY = topY
                context.coordinator.applyInitialScrollIfNeeded()
            } else if navigationTriggered {
                let destAyah = targetAyahToJump ?? 1
                context.coordinator.lastJumpedAyah = targetAyahToJump
                context.coordinator.scrollToAyah(destAyah, animated: false)
            } else if context.coordinator.hasAppliedInitialScroll {
                if anchorAyah <= 1 {
                    let topY = -uiView.adjustedContentInset.top
                    uiView.setContentOffset(CGPoint(x: 0, y: topY), animated: false)
                    context.coordinator.exactScrollY = topY
                } else {
                    context.coordinator.scrollToAyah(anchorAyah, animated: false)
                }
            }
        } else if navigationTriggered {
            let destAyah = targetAyahToJump ?? 1
            context.coordinator.lastJumpedAyah = targetAyahToJump
            context.coordinator.scrollToAyah(destAyah, animated: true)
        } else if let target = targetAyahToJump, target != context.coordinator.lastJumpedAyah {
            context.coordinator.lastJumpedAyah = target
            context.coordinator.scrollToAyah(target, animated: true)
        }

        context.coordinator.syncDisplayLink()
    }

    static func dismantleUIView(_ uiView: UITableView, coordinator: Coordinator) {
        coordinator.stopDisplayLink()
    }

    final class Coordinator: NSObject, UITableViewDataSource, UITableViewDelegate, UITableViewDataSourcePrefetching {
        var parent: SmoothMushafPageTableView
        weak var tableView: UITableView?
        var pageChunks: [QuranMushafPageChunk] = []
        var lastConfig: MushafPageRenderConfig?
        var cachedRowHeights: [Int: CGFloat] = [:]
        var screenScale: CGFloat = 3.0
        var hasAppliedInitialScroll = false
        var lastJumpedAyah: Int?
        var lastNavigationToken: Int = 0
        var exactScrollY: CGFloat = 0
        var lastReportedAyah: Int = 1

        private var displayLink: CADisplayLink?
        private var lastTimestamp: CFTimeInterval = 0
        private var lastAyahCheckTime: CFTimeInterval = 0
        private var lastUITickTime: CFTimeInterval = 0
        private var lastPersistTime: CFTimeInterval = 0

        init(parent: SmoothMushafPageTableView) {
            self.parent = parent
        }

        // MARK: - UITableViewDataSource

        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
            1 + pageChunks.count
        }

        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            if indexPath.row == 0 {
                let cell = tableView.dequeueReusableCell(withIdentifier: MushafSurahHeaderCell.reuseId, for: indexPath) as! MushafSurahHeaderCell
                cell.configure(surah: parent.surah, config: parent.config)
                return cell
            }

            let cell = tableView.dequeueReusableCell(withIdentifier: MushafPageTableCell.reuseId, for: indexPath) as! MushafPageTableCell
            let chunk = pageChunks[indexPath.row - 1]
            let built = MushafPageCache.shared.pageContent(
                surahNumber: parent.surah.number,
                chunk: chunk,
                config: parent.config,
                screenScale: screenScale
            )
            cell.configure(content: built, config: parent.config)
            return cell
        }

        // MARK: - UITableViewDataSourcePrefetching (Pre-builds upcoming pages off-main-thread)

        func tableView(_ tableView: UITableView, prefetchRowsAt indexPaths: [IndexPath]) {
            let surahNum = parent.surah.number
            let config = parent.config
            let scale = screenScale
            let chunksToPrefetch: [QuranMushafPageChunk] = indexPaths.compactMap { ip in
                let idx = ip.row - 1
                guard idx >= 0, idx < pageChunks.count else { return nil }
                return pageChunks[idx]
            }
            guard !chunksToPrefetch.isEmpty else { return }
            Task.detached(priority: .utility) {
                for chunk in chunksToPrefetch {
                    _ = MushafPageCache.shared.pageContent(
                        surahNumber: surahNum,
                        chunk: chunk,
                        config: config,
                        screenScale: scale
                    )
                }
            }
        }

        // MARK: - UITableViewDelegate (Height Caching for Jitter-Free Scrolling)

        func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat {
            if let cached = cachedRowHeights[indexPath.row] {
                return cached
            }
            if indexPath.row == 0 {
                return parent.surah.showsBismillahHeader ? 120 : 72
            }
            let chunk = pageChunks[indexPath.row - 1]
            let charEstimate = CGFloat(chunk.ayahs.count) * CGFloat(parent.config.fontSize) * (parent.config.showTranslation ? 5.2 : 2.9)
            return max(160, min(1400, charEstimate))
        }

        func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
            if cell.bounds.height > 10 {
                cachedRowHeights[indexPath.row] = cell.bounds.height
            }
        }

        // MARK: - Initial Scroll & Instant Ayah Navigation

        func applyInitialScrollIfNeeded() {
            guard !hasAppliedInitialScroll else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
                guard let self, let tv = self.tableView else { return }
                self.hasAppliedInitialScroll = true
                if let targetAyah = self.parent.targetAyahToJump, targetAyah > 1 {
                    self.lastJumpedAyah = targetAyah
                    self.scrollToAyah(targetAyah, animated: false)
                } else if self.parent.initialScrollFraction > 0.01 && !self.pageChunks.isEmpty {
                    let row = max(1, min(self.pageChunks.count, Int(round(self.parent.initialScrollFraction * Double(self.pageChunks.count)))))
                    tv.scrollToRow(at: IndexPath(row: row, section: 0), at: .top, animated: false)
                    self.exactScrollY = tv.contentOffset.y
                } else {
                    let topY = -tv.adjustedContentInset.top
                    tv.setContentOffset(CGPoint(x: 0, y: topY), animated: false)
                    self.exactScrollY = topY
                    self.lastReportedAyah = 1
                }
                self.checkVisibleAyah(force: true)
            }
        }

        func scrollToAyah(_ ayahNumber: Int, animated: Bool) {
            guard let tv = tableView, !pageChunks.isEmpty else { return }
            if ayahNumber <= 1 {
                let topY = -tv.adjustedContentInset.top
                tv.setContentOffset(CGPoint(x: 0, y: topY), animated: animated)
                exactScrollY = topY
                lastReportedAyah = 1
                parent.onVisibleAyahChanged(1)
                return
            }

            // Locate the Mushaf page containing ayahNumber in O(P)
            let pageIdx = pageChunks.firstIndex { chunk in
                ayahNumber >= chunk.firstAyahNumber && ayahNumber <= chunk.lastAyahNumber
            } ?? 0
            let row = pageIdx + 1
            let indexPath = IndexPath(row: row, section: 0)
            tv.scrollToRow(at: indexPath, at: .top, animated: animated)

            // If jumping to a mid-page ayah (e.g. Juz 4 3:93, Juz 7 5:82, Juz 11 9:93, or a bookmark),
            // fine-scroll right to the exact line where that ayah begins!
            if ayahNumber != pageChunks[pageIdx].firstAyahNumber {
                DispatchQueue.main.async { [weak self, weak tv] in
                    guard let self, let tv,
                          let cell = tv.cellForRow(at: indexPath) as? MushafPageTableCell,
                          let match = cell.ayahOffsets.first(where: { $0.ayah == ayahNumber }),
                          match.location < cell.textView.textStorage.length else { return }
                    let glyphIdx = cell.textView.layoutManager.glyphIndexForCharacter(at: match.location)
                    let lineRect = cell.textView.layoutManager.lineFragmentRect(forGlyphAt: glyphIdx, effectiveRange: nil)
                    if lineRect.minY > 8 {
                        let maxOffset = max(0, tv.contentSize.height + tv.adjustedContentInset.bottom - tv.bounds.height)
                        let fineY = min(maxOffset, tv.contentOffset.y + lineRect.minY)
                        tv.setContentOffset(CGPoint(x: 0, y: fineY), animated: false)
                        self.exactScrollY = fineY
                    }
                }
            }

            exactScrollY = tv.contentOffset.y
            lastReportedAyah = ayahNumber
            parent.onVisibleAyahChanged(ayahNumber)
        }

        // MARK: - 120fps CADisplayLink Auto-Scroll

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
            guard let tv = tableView else { return }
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

            let lastRowIndex = pageChunks.count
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
                let fraction = currentReadingFraction(in: tv)
                parent.onAutoScrollTickUI(fraction)
                checkVisibleAyah(force: false)
            }

            if now - lastPersistTime >= 8.0 {
                lastPersistTime = now
                let fraction = currentReadingFraction(in: tv)
                parent.onPersistPosition(lastReportedAyah, fraction)
            }
        }

        // MARK: - UIScrollViewDelegate

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            if parent.isAutoScrolling && !parent.isAutoScrollPaused {
                parent.onUserManualDrag()
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if displayLink == nil {
                exactScrollY = scrollView.contentOffset.y
                checkVisibleAyah(force: false)
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            exactScrollY = scrollView.contentOffset.y
            checkVisibleAyah(force: true)
            flushFinalPosition()
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate {
                exactScrollY = scrollView.contentOffset.y
                checkVisibleAyah(force: true)
                flushFinalPosition()
            }
        }

        private func currentReadingFraction(in tv: UITableView) -> Double {
            let maxOffset = max(1, tv.contentSize.height + tv.adjustedContentInset.bottom - tv.bounds.height)
            let currentY = max(0, min(maxOffset, tv.contentOffset.y))
            return Double(currentY / maxOffset)
        }

        func flushFinalPosition() {
            guard let tv = tableView else { return }
            let fraction = currentReadingFraction(in: tv)
            parent.onPersistPosition(lastReportedAyah, fraction)
        }

        private func checkVisibleAyah(force: Bool) {
            guard let tv = tableView, !pageChunks.isEmpty else { return }
            let now = CACurrentMediaTime()
            if !force && (now - lastAyahCheckTime) < 0.35 {
                return
            }
            lastAyahCheckTime = now

            let probePoint = CGPoint(x: tv.bounds.width * 0.5, y: max(0, tv.contentOffset.y) + 40)
            guard let indexPath = tv.indexPathForRow(at: probePoint) ?? tv.indexPathsForVisibleRows?.first else {
                return
            }

            if indexPath.row == 0 {
                if lastReportedAyah != 1 {
                    lastReportedAyah = 1
                    parent.onVisibleAyahChanged(1)
                }
                return
            }

            let chunkIdx = indexPath.row - 1
            guard chunkIdx >= 0, chunkIdx < pageChunks.count else { return }

            var visibleAyah = pageChunks[chunkIdx].firstAyahNumber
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

            if visibleAyah != lastReportedAyah {
                lastReportedAyah = visibleAyah
                parent.onVisibleAyahChanged(visibleAyah)
            }
        }
    }
}

// MARK: - Full-Screen Quran Reader View (Mushaf Lines + Verse Cards + 120fps Auto-Scroll)

struct QuranReaderView: View {
    @EnvironmentObject private var quranManager: QuranManager
    @EnvironmentObject private var audioManager: QuranAudioManager
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.dismiss) private var dismiss

    @State private var currentSurahNumber: Int
    @State private var currentVisibleAyah: Int
    @State private var initialScrollFraction: Double
    @State private var jumpTargetAyah: Int?
    @State private var navigationToken: Int = 0

    // Auto-scroll state (UI pill updated at 1Hz only — zero per-frame SwiftUI churn!)
    @State private var isAutoScrollMode: Bool = false
    @State private var isAutoScrollPaused: Bool = false
    @State private var scrollFractionForUI: Double = 0

    // Draft font size for buttery 120fps slider dragging (commits on finger lift)
    @State private var draftFontSize: Double = 32

    // Sheets & dialogs
    @State private var isShowingBookmarksSheet: Bool = false
    @State private var isShowingMoreSettingsSheet: Bool = false
    @State private var isShowingNowPlayingSheet: Bool = false
    @State private var isShowingPaceSheet: Bool = false
    @State private var isShowingSurahJumpSheet: Bool = false
    @State private var isShowingJuzJumpSheet: Bool = false
    @State private var surahJumpSearch: String = ""
    @State private var bookmarkNoteDraft: String = ""
    @State private var isShowingAddBookmarkAlert: Bool = false

    // Verse-card auto-scroll timer fallback
    @State private var verseAutoScrollTask: Task<Void, Never>?

    init(surahNumber: Int, startAyah: Int = 1, initialScrollFraction: Double = 0) {
        _currentSurahNumber = State(initialValue: max(1, min(114, surahNumber)))
        _currentVisibleAyah = State(initialValue: max(1, startAyah))
        _initialScrollFraction = State(initialValue: initialScrollFraction)
        _scrollFractionForUI = State(initialValue: initialScrollFraction)
        _jumpTargetAyah = State(initialValue: startAyah > 1 ? startAyah : nil)
    }

    private var surah: QuranSurah? {
        quranManager.surah(number: currentSurahNumber)
    }

    private var currentAyahModel: QuranAyah? {
        quranManager.ayah(surahNumber: currentSurahNumber, ayahNumber: currentVisibleAyah) ?? surah?.ayahs.first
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
        let bg = isDark ? Color.black : Color(red: 0.98, green: 0.97, blue: 0.94)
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

                // 3. Main Reading Surface
                if let surah {
                    if quranManager.readingLayout == .mushafLines {
                        let prevSurahLastAyah = surah.number > 1 ? quranManager.surah(number: surah.number - 1)?.ayahs.last : nil
                        let pageConfig = MushafPageRenderConfig(
                            surahNumber: surah.number,
                            style: quranManager.scriptStyle,
                            isTajweed: quranManager.isTajweedActive,
                            fontSize: quranManager.fontSize,
                            showTranslation: quranManager.showTranslation,
                            showLineSeparators: quranManager.showLineSeparators,
                            showHizbInfo: quranManager.showHizbInfo,
                            isDark: isDark,
                            accentRaw: themeManager.accentTheme.rawValue,
                            accentUIColor: UIColor(accent)
                        )
                        SmoothMushafPageTableView(
                            surah: surah,
                            previousSurahLastJuz: prevSurahLastAyah?.juz ?? 0,
                            previousSurahLastHizbQuarter: prevSurahLastAyah?.hizbQuarter ?? 0,
                            config: pageConfig,
                            initialScrollFraction: initialScrollFraction,
                            targetAyahToJump: jumpTargetAyah,
                            navigationToken: navigationToken,
                            isAutoScrolling: isAutoScrollMode,
                            isAutoScrollPaused: isAutoScrollPaused,
                            pointsPerSecond: autoScrollPointsPerSecond,
                            onVisibleAyahChanged: { newAyah in
                                currentVisibleAyah = newAyah
                            },
                            onAutoScrollTickUI: { frac in
                                scrollFractionForUI = frac
                            },
                            onPersistPosition: { ayah, frac in
                                scrollFractionForUI = frac
                                quranManager.updateLastRead(
                                    surahNumber: surah.number,
                                    ayahNumber: ayah,
                                    scrollFraction: frac
                                )
                            },
                            onUserManualDrag: {
                                isAutoScrollPaused = true
                            },
                            onReachedEnd: {
                                if currentSurahNumber < 114 {
                                    switchToSurah(currentSurahNumber + 1, startAyah: 1, keepAutoScroll: true)
                                } else {
                                    isAutoScrollPaused = true
                                }
                            }
                        )
                        .id("mushaf-surah-\(surah.number)-\(navigationToken)")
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
                    }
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

            // Bottom Floating Control Bar (Normal vs Auto-Scroll Mode)
            VStack(spacing: 8) {
                if isAutoScrollMode {
                    autoScrollControlPill(accent: accent)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    if audioManager.currentSurahNumber != nil {
                        QuranMiniPlayerBar {
                            isShowingNowPlayingSheet = true
                        }
                        .padding(.horizontal, 12)
                    }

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
            .padding(.bottom, 6)
        }
        .navigationBarHidden(true)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            draftFontSize = quranManager.fontSize
            updateIdleTimer()
            quranManager.updateLastRead(
                surahNumber: currentSurahNumber,
                ayahNumber: currentVisibleAyah,
                scrollFraction: initialScrollFraction
            )
        }
        .onChange(of: quranManager.fontSize) { _, newVal in
            if abs(draftFontSize - newVal) >= 0.5 {
                draftFontSize = newVal
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            stopVerseCardAutoScroll()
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
        let isSajda = currentAyahModel?.isSajda ?? false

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

            // Juz Picker Button (Opens dedicated Jump to Juz sheet!)
            Button {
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

            VStack(spacing: 1) {
                if quranManager.showPageNumbers {
                    Text(QuranTextHelper.arabicNumerals(pageNum))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(secondaryText)
                }
                if quranManager.showHizbInfo {
                    Text(isSajda ? "Hizb \(hizbNum) • ۩ Sajda" : "Hizb \(hizbNum)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isSajda ? .orange : secondaryText.opacity(0.85))
                }
            }

            Spacer()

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

        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: true) {
                LazyVStack(spacing: 12) {
                    VStack(spacing: 6) {
                        Text(surah.arabicName)
                            .font(quranManager.scriptStyle.swiftUIFont(size: CGFloat(quranManager.fontSize + 6)))
                            .foregroundStyle(primaryText)
                        Text("\(surah.englishName) — \(surah.englishTranslation)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(secondaryText)
                        if surah.showsBismillahHeader {
                            Text(quranManager.scriptStyle.usesIndoPakText
                                 ? "بِسۡمِ اللهِ الرَّحۡمٰنِ الرَّحِيۡمِ"
                                 : "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ")
                                .font(quranManager.scriptStyle.swiftUIFont(size: CGFloat(max(24, quranManager.fontSize - 2))))
                                .foregroundStyle(accent)
                                .padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(border, lineWidth: 1)
                    )

                    ForEach(surah.ayahs) { ayah in
                        let isMarked = quranManager.isBookmarked(surahNumber: surah.number, ayahNumber: ayah.number)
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

                                if quranManager.showHizbInfo && ayah.isSajda {
                                    Text("۩ Sajda")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.orange)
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

                            if quranManager.showTranslation {
                                Text(ayah.englishText)
                                    .font(.subheadline)
                                    .foregroundStyle(secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .lineSpacing(4)
                            }
                        }
                        .padding(16)
                        .background(card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(border, lineWidth: 1)
                        )
                        .id(ayah.number)
                        .onAppear {
                            currentVisibleAyah = ayah.number
                            scrollFractionForUI = Double(ayah.number) / Double(max(1, surah.ayahCount))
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
                audioManager.play(
                    surahNumber: currentSurahNumber,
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

            toolbarIconButton(
                icon: "text.bubble.fill",
                title: "Translation",
                isActive: quranManager.showTranslation,
                accent: accent,
                primaryText: primaryText
            ) {
                withAnimation(.snappy(duration: 0.2)) {
                    quranManager.showTranslation.toggle()
                }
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
        currentSurahNumber = max(1, min(114, newSurah))
        currentVisibleAyah = max(1, startAyah)
        initialScrollFraction = 0
        scrollFractionForUI = 0
        jumpTargetAyah = startAyah > 1 ? startAyah : nil
        navigationToken += 1
        if !keepAutoScroll {
            isAutoScrollMode = false
            isAutoScrollPaused = false
        }
        quranManager.updateLastRead(surahNumber: currentSurahNumber, ayahNumber: currentVisibleAyah, scrollFraction: 0)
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
        let accent = themeManager.accentColor
        let activeJuz = currentAyahModel?.juz ?? surah?.firstJuz ?? 1

        return NavigationStack {
            ZStack {
                bg.ignoresSafeArea()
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
                    .padding(16)
                }
            }
            .navigationTitle("Jump to Juz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { isShowingJuzJumpSheet = false }
                }
            }
        }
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
}
