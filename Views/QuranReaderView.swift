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

// MARK: - Custom UITextView With Viewport-Only Horizontal Line Separators (120fps Safe)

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

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard showsLineSeparators, textStorage.length > 0 else { return }

        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.setStrokeColor(separatorColor.cgColor)
        ctx.setLineWidth(0.75)

        let insetTop = textContainerInset.top
        let insetLeft = textContainerInset.left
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
}

// MARK: - Locked-120fps Sub-Pixel CADisplayLink Auto-Scrolling Mushaf Surface

struct SmoothMushafScrollView: UIViewRepresentable {
    let attributedText: NSAttributedString
    let renderVersion: Int
    let ayahCharOffsets: [(ayah: Int, location: Int)]
    let initialScrollFraction: Double
    let targetAyahToJump: Int?
    let isDark: Bool
    let showLineSeparators: Bool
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

    func makeUIView(context: Context) -> MushafLineTextView {
        // Explicit TextKit 1 layoutManager + non-contiguous layout so switching to Tajweed
        // on long surahs (Al-Baqarah) only lays out the visible viewport (~10 lines) instead of 600+ lines!
        let textView = MushafLineTextView(usingTextLayoutManager: false)
        textView.layoutManager.allowsNonContiguousLayout = true
        textView.isEditable = false
        textView.isSelectable = false
        textView.backgroundColor = .clear
        textView.showsVerticalScrollIndicator = true
        textView.alwaysBounceVertical = true
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 130, right: 16)
        textView.textContainer.lineFragmentPadding = 0
        textView.delegate = context.coordinator
        textView.attributedText = attributedText
        textView.showsLineSeparators = showLineSeparators
        textView.separatorColor = isDark
            ? UIColor.white.withAlphaComponent(0.14)
            : UIColor.black.withAlphaComponent(0.12)
        context.coordinator.textView = textView
        context.coordinator.lastRenderVersion = renderVersion
        context.coordinator.applyInitialScrollIfNeeded()
        return textView
    }

    func updateUIView(_ uiView: MushafLineTextView, context: Context) {
        context.coordinator.parent = self
        uiView.showsLineSeparators = showLineSeparators
        uiView.separatorColor = isDark
            ? UIColor.white.withAlphaComponent(0.14)
            : UIColor.black.withAlphaComponent(0.12)

        // O(1) version integer check — NEVER compare 60k-char NSAttributedString during scrolling!
        if context.coordinator.lastRenderVersion != renderVersion {
            context.coordinator.lastRenderVersion = renderVersion
            let anchorAyah = context.coordinator.lastReportedAyah
            // Avoid forcing synchronous full-surah layoutIfNeeded() / contentSize on 286-ayah surahs!
            uiView.attributedText = attributedText
            if context.coordinator.hasAppliedInitialScroll {
                if anchorAyah <= 1 {
                    uiView.setContentOffset(.zero, animated: false)
                    context.coordinator.exactScrollY = 0
                } else {
                    context.coordinator.scrollToAyah(anchorAyah, animated: false)
                }
            }
        }

        if let target = targetAyahToJump, target != context.coordinator.lastJumpedAyah {
            context.coordinator.lastJumpedAyah = target
            context.coordinator.scrollToAyah(target, animated: true)
        }

        context.coordinator.syncDisplayLink()
    }

    static func dismantleUIView(_ uiView: MushafLineTextView, coordinator: Coordinator) {
        coordinator.stopDisplayLink()
        coordinator.flushFinalPosition()
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: SmoothMushafScrollView
        weak var textView: MushafLineTextView?
        var hasAppliedInitialScroll = false
        var lastRenderVersion: Int = -1
        var lastJumpedAyah: Int?
        var exactScrollY: CGFloat = 0

        private var displayLink: CADisplayLink?
        private var lastTimestamp: CFTimeInterval = 0
        private var lastAyahCheckTime: CFTimeInterval = 0
        private var lastUITickTime: CFTimeInterval = 0
        private var lastPersistTime: CFTimeInterval = 0
        var lastReportedAyah: Int = 1

        init(parent: SmoothMushafScrollView) {
            self.parent = parent
        }

        func applyInitialScrollIfNeeded() {
            guard !hasAppliedInitialScroll else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
                guard let self, let tv = self.textView else { return }
                self.hasAppliedInitialScroll = true
                if let targetAyah = self.parent.targetAyahToJump, targetAyah > 1 {
                    self.lastJumpedAyah = targetAyah
                    self.scrollToAyah(targetAyah, animated: false)
                } else if self.parent.initialScrollFraction > 0.01 {
                    tv.layoutIfNeeded()
                    let maxOffset = max(0, tv.contentSize.height - tv.bounds.height)
                    let y = maxOffset * CGFloat(self.parent.initialScrollFraction)
                    tv.setContentOffset(CGPoint(x: 0, y: y), animated: false)
                    self.exactScrollY = y
                } else {
                    self.exactScrollY = tv.contentOffset.y
                }
                self.checkVisibleAyah(force: true)
            }
        }

        func scrollToAyah(_ ayahNumber: Int, animated: Bool) {
            guard let tv = textView else { return }
            if ayahNumber <= 1 {
                tv.setContentOffset(.zero, animated: animated)
                exactScrollY = 0
                return
            }
            guard let match = parent.ayahCharOffsets.first(where: { $0.ayah == ayahNumber }) else { return }
            let range = NSRange(location: match.location, length: 1)
            let glyphRange = tv.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let rect = tv.layoutManager.boundingRect(forGlyphRange: glyphRange, in: tv.textContainer)
            let rawY = max(0, rect.origin.y + tv.textContainerInset.top - 12)
            let estimatedMax = tv.contentSize.height - tv.bounds.height
            let y = estimatedMax > 0 ? min(estimatedMax, rawY) : rawY
            tv.setContentOffset(CGPoint(x: 0, y: y), animated: animated)
            exactScrollY = y
        }

        func syncDisplayLink() {
            let shouldRun = parent.isAutoScrolling && !parent.isAutoScrollPaused
            if shouldRun {
                if displayLink == nil {
                    if let tv = textView {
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
            guard let tv = textView else { return }
            if lastTimestamp == 0 {
                lastTimestamp = link.timestamp
                exactScrollY = tv.contentOffset.y
                return
            }
            let dt = min(0.05, max(0, link.timestamp - lastTimestamp))
            lastTimestamp = link.timestamp

            let maxOffset = max(0, tv.contentSize.height - tv.bounds.height)
            guard maxOffset > 2 else { return }

            // Sub-pixel floating-point accumulator keeps slow & fast paces silky smooth at 60/120Hz
            exactScrollY += parent.pointsPerSecond * CGFloat(dt)
            if exactScrollY >= maxOffset {
                exactScrollY = maxOffset
                tv.contentOffset = CGPoint(x: 0, y: maxOffset)
                flushFinalPosition()
                stopDisplayLink()
                parent.onReachedEnd()
                return
            }

            tv.contentOffset = CGPoint(x: 0, y: exactScrollY)

            // Update 1/4 Juz pill at most once per second (1Hz) — zero SwiftUI overhead per frame!
            let now = link.timestamp
            if now - lastUITickTime >= 1.0 {
                lastUITickTime = now
                let fraction = Double(exactScrollY / maxOffset)
                parent.onAutoScrollTickUI(fraction)
                checkVisibleAyah(force: false)
            }

            // Persist Last Read periodically (every 8s) during long auto-scroll sessions
            if now - lastPersistTime >= 8.0 {
                lastPersistTime = now
                let fraction = Double(exactScrollY / maxOffset)
                parent.onPersistPosition(lastReportedAyah, fraction)
            }
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            if parent.isAutoScrolling && !parent.isAutoScrollPaused {
                parent.onUserManualDrag()
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            // Keep accumulator synced when user drags manually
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

        func flushFinalPosition() {
            guard let tv = textView else { return }
            let maxOffset = max(1, tv.contentSize.height - tv.bounds.height)
            let currentY = max(0, min(maxOffset, tv.contentOffset.y))
            let fraction = Double(currentY / maxOffset)
            parent.onPersistPosition(lastReportedAyah, fraction)
        }

        private func checkVisibleAyah(force: Bool) {
            guard let tv = textView, !parent.ayahCharOffsets.isEmpty else { return }
            let now = CACurrentMediaTime()
            if !force && (now - lastAyahCheckTime) < 0.45 {
                return
            }
            lastAyahCheckTime = now

            let probePoint = CGPoint(x: tv.bounds.width * 0.5, y: max(0, tv.contentOffset.y) + 36)
            let charIndex = tv.layoutManager.characterIndex(
                for: probePoint,
                in: tv.textContainer,
                fractionOfDistanceBetweenInsertionPoints: nil
            )

            // Binary search over sorted ayahCharOffsets (O(log N) instead of O(N))
            var lo = 0
            var hi = parent.ayahCharOffsets.count - 1
            var foundIdx = 0
            while lo <= hi {
                let mid = (lo + hi) / 2
                if parent.ayahCharOffsets[mid].location <= charIndex {
                    foundIdx = mid
                    lo = mid + 1
                } else {
                    hi = mid - 1
                }
            }

            let visibleAyah = parent.ayahCharOffsets[foundIdx].ayah
            if visibleAyah != lastReportedAyah {
                lastReportedAyah = visibleAyah
                parent.onVisibleAyahChanged(visibleAyah)
            }
        }
    }
}

// MARK: - In-Memory Mushaf Render Cache (Instant Script Switching Without UI Freeze)

private final class MushafRenderCache {
    static let shared = MushafRenderCache()
    private let lock = NSLock()
    private var entries: [String: (attributed: NSAttributedString, offsets: [(ayah: Int, location: Int)])] = [:]
    private var order: [String] = []
    private let maxEntries = 12

    func get(_ key: String) -> (attributed: NSAttributedString, offsets: [(ayah: Int, location: Int)])? {
        lock.lock()
        defer { lock.unlock() }
        return entries[key]
    }

    func set(_ key: String, value: (attributed: NSAttributedString, offsets: [(ayah: Int, location: Int)])) {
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

    // Cached Mushaf text (built off-main-thread & cached across script switches!)
    @State private var cachedMushafText: NSAttributedString = NSAttributedString()
    @State private var cachedAyahOffsets: [(ayah: Int, location: Int)] = []
    @State private var mushafRenderVersion: Int = 0
    @State private var isBuildingSurahText: Bool = false

    // Auto-scroll state (UI pill updated at 1Hz only — zero per-frame SwiftUI churn!)
    @State private var isAutoScrollMode: Bool = false
    @State private var isAutoScrollPaused: Bool = false
    @State private var scrollFractionForUI: Double = 0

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

    /// Cache key that triggers a single rebuild of the Mushaf NSAttributedString when visual inputs change.
    private var mushafCacheKey: String {
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        return "\(currentSurahNumber)-\(quranManager.scriptStyle.rawValue)-\(quranManager.isTajweedActive)-\(Int(quranManager.fontSize))-\(quranManager.showTranslation)-\(isDark)-\(themeManager.accentTheme.rawValue)"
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
                        ZStack {
                            if cachedMushafText.length > 0 {
                                SmoothMushafScrollView(
                                    attributedText: cachedMushafText,
                                    renderVersion: mushafRenderVersion,
                                    ayahCharOffsets: cachedAyahOffsets,
                                    initialScrollFraction: initialScrollFraction,
                                    targetAyahToJump: jumpTargetAyah,
                                    isDark: isDark,
                                    showLineSeparators: quranManager.showLineSeparators,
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
                                .id("mushaf-surah-\(surah.number)")
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }

                            if isBuildingSurahText {
                                ProgressView()
                                    .tint(accent)
                            }
                        }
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
        .task(id: mushafCacheKey) {
            await rebuildCachedMushafText()
        }
        .onAppear {
            updateIdleTimer()
            quranManager.updateLastRead(
                surahNumber: currentSurahNumber,
                ayahNumber: currentVisibleAyah,
                scrollFraction: initialScrollFraction
            )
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

    // MARK: - Off-Main-Thread Cached Mushaf Builder (Instant Script Switching!)

    private func makeCacheKey(
        surahNumber: Int,
        style: QuranScriptStyle,
        isTajweed: Bool,
        fontSize: Double,
        showTranslation: Bool,
        isDark: Bool,
        accentRaw: String
    ) -> String {
        "\(surahNumber)-\(style.rawValue)-\(isTajweed)-\(Int(fontSize))-\(showTranslation)-\(isDark)-\(accentRaw)"
    }

    private func rebuildCachedMushafText() async {
        guard let surah else { return }
        let isDark = themeManager.isDark(systemScheme: systemScheme)
        let style = quranManager.scriptStyle
        let isTajweed = quranManager.isTajweedActive
        let fontSize = quranManager.fontSize
        let showTrans = quranManager.showTranslation
        let accentRaw = themeManager.accentTheme.rawValue
        let accentUIColor = UIColor(themeManager.accentColor)
        let screenScale = UIScreen.main.scale
        let key = makeCacheKey(
            surahNumber: surah.number,
            style: style,
            isTajweed: isTajweed,
            fontSize: fontSize,
            showTranslation: showTrans,
            isDark: isDark,
            accentRaw: accentRaw
        )

        // Instant hit from in-memory LRU cache (< 1ms!)
        if let hit = MushafRenderCache.shared.get(key) {
            cachedMushafText = hit.attributed
            cachedAyahOffsets = hit.offsets
            mushafRenderVersion += 1
            isBuildingSurahText = false
        } else {
            isBuildingSurahText = true

            let built = await Task.detached(priority: .userInitiated) {
                Self.buildMushafAttributedText(
                    surah: surah,
                    style: style,
                    isTajweed: isTajweed,
                    fontSize: fontSize,
                    showTranslation: showTrans,
                    isDark: isDark,
                    accentUIColor: accentUIColor,
                    screenScale: screenScale
                )
            }.value

            guard !Task.isCancelled else { return }
            MushafRenderCache.shared.set(key, value: built)
            cachedMushafText = built.attributed
            cachedAyahOffsets = built.offsets
            mushafRenderVersion += 1
            isBuildingSurahText = false
        }

        // Background pre-warm of Mushaf Tajweed & Mushaf so switching styles is 0ms!
        let stylesToPrewarm: [(QuranScriptStyle, Bool)] = [(.mushafTajweed, true), (.mushaf, false)]
        for (preStyle, preTajweed) in stylesToPrewarm {
            let preKey = makeCacheKey(
                surahNumber: surah.number,
                style: preStyle,
                isTajweed: preTajweed,
                fontSize: fontSize,
                showTranslation: showTrans,
                isDark: isDark,
                accentRaw: accentRaw
            )
            if MushafRenderCache.shared.get(preKey) == nil {
                Task.detached(priority: .utility) {
                    let prebuilt = Self.buildMushafAttributedText(
                        surah: surah,
                        style: preStyle,
                        isTajweed: preTajweed,
                        fontSize: fontSize,
                        showTranslation: showTrans,
                        isDark: isDark,
                        accentUIColor: accentUIColor,
                        screenScale: screenScale
                    )
                    MushafRenderCache.shared.set(preKey, value: prebuilt)
                }
            }
        }
    }

    nonisolated private static func buildMushafAttributedText(
        surah: QuranSurah,
        style: QuranScriptStyle,
        isTajweed: Bool,
        fontSize: Double,
        showTranslation: Bool,
        isDark: Bool,
        accentUIColor: UIColor,
        screenScale: CGFloat
    ) -> (attributed: NSAttributedString, offsets: [(ayah: Int, location: Int)]) {
        let result = NSMutableAttributedString()
        result.beginEditing()
        var offsets: [(ayah: Int, location: Int)] = []
        offsets.reserveCapacity(surah.ayahCount)

        let arabicFont = style.uiFont(size: CGFloat(fontSize))
        let headerFont = style.uiFont(size: CGFloat(fontSize + 8))
        let translationFont = UIFont.systemFont(ofSize: CGFloat(max(14, fontSize * 0.48)), weight: .regular)

        let baseColor: UIColor = isDark ? .white : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        let mutedColor: UIColor = isDark ? UIColor.white.withAlphaComponent(0.62) : UIColor.black.withAlphaComponent(0.55)
        let circleStrokeColor: UIColor = isDark ? UIColor.white.withAlphaComponent(0.75) : UIColor.black.withAlphaComponent(0.60)

        // Centered Surah Calligraphy Header
        let headerPara = NSMutableParagraphStyle()
        headerPara.alignment = .center
        headerPara.baseWritingDirection = .rightToLeft
        headerPara.paragraphSpacing = 14
        result.append(
            NSAttributedString(
                string: "\(surah.arabicName)\n",
                attributes: [
                    .font: headerFont,
                    .foregroundColor: baseColor,
                    .paragraphStyle: headerPara
                ]
            )
        )

        if surah.showsBismillahHeader {
            let bismillah = style.usesIndoPakText
                ? "بِسۡمِ اللهِ الرَّحۡمٰنِ الرَّحِيۡمِ\n"
                : "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ\n"
            let bisPara = NSMutableParagraphStyle()
            bisPara.alignment = .center
            bisPara.baseWritingDirection = .rightToLeft
            bisPara.paragraphSpacing = 18
            result.append(
                NSAttributedString(
                    string: bismillah,
                    attributes: [
                        .font: arabicFont,
                        .foregroundColor: accentUIColor,
                        .paragraphStyle: bisPara
                    ]
                )
            )
        }

        // Natural RTL .right alignment eliminates stretched gaps after ayah circles!
        let bodyPara = NSMutableParagraphStyle()
        bodyPara.alignment = .right
        bodyPara.baseWritingDirection = .rightToLeft
        bodyPara.lineSpacing = CGFloat(max(14, fontSize * 0.52))
        bodyPara.paragraphSpacing = showTranslation ? 8 : 4

        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: arabicFont,
            .foregroundColor: baseColor,
            .paragraphStyle: bodyPara
        ]

        let transPara = NSMutableParagraphStyle()
        transPara.alignment = .left
        transPara.baseWritingDirection = .leftToRight
        transPara.lineSpacing = 4
        transPara.paragraphSpacing = 18

        let transAttrs: [NSAttributedString.Key: Any] = [
            .font: translationFont,
            .foregroundColor: mutedColor,
            .paragraphStyle: transPara
        ]

        let newlineAttr = NSAttributedString(string: "\n")

        for ayah in surah.ayahs {
            offsets.append((ayah: ayah.number, location: result.length))

            if style.usesIndoPakText {
                let rawText = QuranTextHelper.cleanedAyahText(
                    ayah.indopakText,
                    surahNumber: surah.number,
                    ayahNumber: ayah.number,
                    isTajweed: false,
                    scriptStyle: .indopak
                )
                result.append(NSAttributedString(string: rawText, attributes: bodyAttrs))
            } else if isTajweed {
                let rawText = QuranTextHelper.cleanedAyahText(
                    ayah.tajweedText,
                    surahNumber: surah.number,
                    ayahNumber: ayah.number,
                    isTajweed: true,
                    scriptStyle: style
                )
                TajweedParser.appendParsed(
                    from: rawText,
                    font: arabicFont,
                    baseColor: baseColor,
                    isDark: isDark,
                    paragraphStyle: bodyPara,
                    to: result
                )
            } else if style == .mushaf {
                // Plain Mushaf uses KFGQPCUthmanicHafs.ttf with tag-stripped Madinah Mushaf text
                // so all 272 Lam-Alif words (e.g. وَبِٱلْأَخِرَةِ) render identically to Mushaf Tajweed!
                let rawTagged = QuranTextHelper.cleanedAyahText(
                    ayah.tajweedText,
                    surahNumber: surah.number,
                    ayahNumber: ayah.number,
                    isTajweed: true,
                    scriptStyle: .mushaf
                )
                let plainMushaf = TajweedParser.plainText(from: rawTagged)
                result.append(NSAttributedString(string: plainMushaf, attributes: bodyAttrs))
            } else {
                let rawText = QuranTextHelper.cleanedAyahText(
                    ayah.uthmaniText,
                    surahNumber: surah.number,
                    ayahNumber: ayah.number,
                    isTajweed: false,
                    scriptStyle: style
                )
                result.append(NSAttributedString(string: rawText, attributes: bodyAttrs))
            }

            // Crisp Vector Circle Ayah Number Badge (Centered Numeral Across All 4 Fonts)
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

            if showTranslation {
                result.append(newlineAttr)
                result.append(NSAttributedString(string: "\(ayah.number). \(ayah.englishText)\n", attributes: transAttrs))
            }
        }

        result.endEditing()
        return (result, offsets)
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
        cachedMushafText = NSAttributedString()
        cachedAyahOffsets = []
        currentSurahNumber = max(1, min(114, newSurah))
        currentVisibleAyah = max(1, startAyah)
        initialScrollFraction = 0
        scrollFractionForUI = 0
        jumpTargetAyah = startAyah > 1 ? startAyah : nil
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
                                Text("Font Size")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(primaryText)
                                Spacer()
                                Text("سُورَةُ")
                                    .font(quranManager.scriptStyle.swiftUIFont(size: CGFloat(quranManager.fontSize)))
                                    .foregroundStyle(accent)
                            }
                            Slider(value: $quranManager.fontSize, in: 20...48, step: 1)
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
