import Foundation
import AVFoundation
import MediaPlayer
import Combine

enum QuranAudioRepeatMode: String, CaseIterable, Identifiable {
    case off = "Off"
    case repeatAyah = "Repeat Ayah"
    case repeatSurah = "Repeat Surah"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .off: return "repeat"
        case .repeatAyah: return "repeat.1"
        case .repeatSurah: return "repeat"
        }
    }
}

/// High-quality Quran audio playback & offline download manager.
/// Supports streaming over HTTPS, local offline MP3 downloads per surah, background playback,
/// Lock Screen / Control Center / AirPods controls (`MPNowPlayingInfoCenter`), and automatic
/// coordination with Athan previews.
@MainActor
final class QuranAudioManager: NSObject, ObservableObject {
    // MARK: - Published Playback State

    @Published var selectedReciter: QuranReciter {
        didSet {
            UserDefaults.standard.set(selectedReciter.rawValue, forKey: selectedReciterKey)
            refreshDownloadedIndex()
        }
    }

    @Published var backgroundAudioEnabled: Bool {
        didSet {
            UserDefaults.standard.set(backgroundAudioEnabled, forKey: backgroundAudioKey)
        }
    }

    @Published var autoAdvanceNextSurah: Bool {
        didSet {
            UserDefaults.standard.set(autoAdvanceNextSurah, forKey: autoAdvanceNextSurahKey)
        }
    }

    /// Audio playback speed (`0.5x ... 2.0x`, default `1.0x`).
    @Published var playbackRate: Float {
        didSet {
            let clamped = max(0.5, min(2.0, (playbackRate * 4).rounded() / 4))
            if abs(clamped - playbackRate) > 0.001 {
                playbackRate = clamped
                return
            }
            UserDefaults.standard.set(Double(playbackRate), forKey: playbackRateKey)
            player?.defaultRate = playbackRate
            if isPlaying {
                player?.rate = playbackRate
            }
            updateNowPlayingInfo()
        }
    }

    /// Player volume (`0.0 ... 1.0`, default `1.0`).
    @Published var volume: Float {
        didSet {
            let clamped = max(0.0, min(1.0, volume))
            if abs(clamped - volume) > 0.001 {
                volume = clamped
                return
            }
            UserDefaults.standard.set(Double(volume), forKey: volumeKey)
            player?.volume = volume
        }
    }

    @Published var repeatMode: QuranAudioRepeatMode = .off

    var formattedPlaybackRate: String {
        if abs(playbackRate - 1.0) < 0.01 { return "1x" }
        if abs(playbackRate - 1.5) < 0.01 { return "1.5x" }
        if abs(playbackRate - 2.0) < 0.01 { return "2x" }
        return String(format: "%.2gx", playbackRate)
    }

    func cyclePlaybackRate() {
        if playbackRate < 1.45 {
            playbackRate = 1.5
        } else if playbackRate < 1.95 {
            playbackRate = 2.0
        } else {
            playbackRate = 1.0
        }
    }

    func cycleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .repeatAyah
        case .repeatAyah: repeatMode = .repeatSurah
        case .repeatSurah: repeatMode = .off
        }
    }

    func resetAudioSettingsToDefault() {
        playbackRate = 1.0
        volume = 1.0
        repeatMode = .off
    }

    @Published private(set) var currentSurahNumber: Int?
    @Published private(set) var currentPlayingAyah: Int?
    @Published private(set) var currentSurahTitle: String = ""
    @Published private(set) var currentSurahArabic: String = ""
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var isBuffering: Bool = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var playbackError: String?

    // MARK: - Published Offline Download State

    /// Set of surah numbers downloaded locally for the currently selected reciter.
    @Published private(set) var downloadedSurahs: Set<Int> = []
    /// Active download progress (0.0...1.0) keyed by `"\(reciter.rawValue)_\(surahNumber)"`.
    @Published private(set) var downloadProgressByKey: [String: Double] = [:]
    /// Surah keys waiting in the queued batch downloader (Download All / Juz Amma).
    @Published private(set) var queuedDownloadKeys: Set<String> = []
    /// Total bytes cached on disk across all reciters.
    @Published private(set) var totalDownloadedBytes: Int64 = 0

    var isDownloadingAny: Bool {
        !activeTasksByKey.isEmpty || !queuedDownloadKeys.isEmpty
    }

    // MARK: - Notification Name for Audio Session Coordination

    static let quranAudioWillStartNotification = Notification.Name("PrayerApp.QuranAudioWillStart")
    static let athanPreviewWillStartNotification = Notification.Name("PrayerApp.AthanPreviewWillStart")

    // MARK: - Private Properties

    private let selectedReciterKey = "quran_selected_reciter_v1"
    private let backgroundAudioKey = "quran_background_audio_v1"
    private let autoAdvanceNextSurahKey = "quran_auto_advance_next_surah_v1"
    private let playbackRateKey = "quran_playback_rate_v1"
    private let volumeKey = "quran_audio_volume_v1"

    private var player: AVPlayer?
    private var timeObserverToken: Any?
    private var itemStatusObserver: NSKeyValueObservation?
    private var playbackEndObserver: NSObjectProtocol?
    private var athanObserver: NSObjectProtocol?
    private var surahLookup: [Int: (english: String, arabic: String)] = [:]
    private var surahAyahLengths: [Int: [Int]] = [:]
    private var activeTimings: [QuranAyahTiming] = []
    private var timingFetchTask: Task<Void, Never>?
    private var pendingSeekAyah: Int?

    private lazy var downloadSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private var activeTasksByKey: [String: URLSessionDownloadTask] = [:]
    private var taskKeyByIdentifier: [Int: (reciter: QuranReciter, surah: Int, key: String)] = [:]
    private var downloadQueue: [(reciter: QuranReciter, surah: Int, key: String)] = []
    private let maxConcurrentDownloads = 3

    // MARK: - Initialization

    override init() {
        let savedReciter = UserDefaults.standard.string(forKey: selectedReciterKey) ?? QuranReciter.mishary.rawValue
        self.selectedReciter = QuranReciter(rawValue: savedReciter) ?? .mishary

        if UserDefaults.standard.object(forKey: backgroundAudioKey) == nil {
            self.backgroundAudioEnabled = true
        } else {
            self.backgroundAudioEnabled = UserDefaults.standard.bool(forKey: backgroundAudioKey)
        }

        if UserDefaults.standard.object(forKey: autoAdvanceNextSurahKey) == nil {
            self.autoAdvanceNextSurah = true
        } else {
            self.autoAdvanceNextSurah = UserDefaults.standard.bool(forKey: autoAdvanceNextSurahKey)
        }

        let savedRate = UserDefaults.standard.double(forKey: playbackRateKey)
        self.playbackRate = (savedRate >= 0.5 && savedRate <= 2.0) ? Float(savedRate) : 1.0

        if UserDefaults.standard.object(forKey: volumeKey) == nil {
            self.volume = 1.0
        } else {
            let savedVol = UserDefaults.standard.double(forKey: volumeKey)
            self.volume = Float(max(0.0, min(1.0, savedVol)))
        }

        super.init()
        setupRemoteCommandCenter()
        refreshDownloadedIndex()

        athanObserver = NotificationCenter.default.addObserver(
            forName: Self.athanPreviewWillStartNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.pause()
            }
        }
    }

    deinit {
        if let playbackEndObserver {
            NotificationCenter.default.removeObserver(playbackEndObserver)
        }
        if let athanObserver {
            NotificationCenter.default.removeObserver(athanObserver)
        }
    }

    // MARK: - Surah Metadata Registration

    func registerSurahs(_ surahs: [QuranSurah]) {
        var map: [Int: (String, String)] = [:]
        var lengths: [Int: [Int]] = [:]
        for s in surahs {
            map[s.number] = (s.englishName, s.arabicName)
            lengths[s.number] = s.ayahs.map { max(6, $0.uthmaniText.count) }
        }
        surahLookup = map
        surahAyahLengths = lengths
    }

    // MARK: - Playback Controls

    func play(surahNumber: Int, startAyah: Int? = nil, englishName: String? = nil, arabicName: String? = nil) {
        let clamped = max(1, min(114, surahNumber))
        let meta = surahLookup[clamped]
        let title = englishName ?? meta?.english ?? "Surah \(clamped)"
        let arabic = arabicName ?? meta?.arabic ?? ""

        // If tapping the currently loaded surah with no new startAyah jump, just toggle play/pause
        if currentSurahNumber == clamped, player != nil {
            if let requested = startAyah, requested > 1, !isPlaying, currentPlayingAyah != requested {
                seekToAyah(requested)
            }
            togglePlayPause()
            return
        }

        startPlaying(
            surahNumber: clamped,
            startAyah: startAyah,
            englishName: title,
            arabicName: arabic,
            reciter: selectedReciter
        )
    }

    func switchReciter(_ reciter: QuranReciter) {
        let wasPlaying = isPlaying
        let activeSurah = currentSurahNumber
        let activeAyah = currentPlayingAyah
        selectedReciter = reciter
        if let activeSurah, wasPlaying {
            startPlaying(
                surahNumber: activeSurah,
                startAyah: activeAyah,
                englishName: currentSurahTitle,
                arabicName: currentSurahArabic,
                reciter: reciter
            )
        }
    }

    func togglePlayPause() {
        guard let player else { return }
        if isPlaying {
            pause()
        } else {
            configureAudioSession()
            NotificationCenter.default.post(name: Self.quranAudioWillStartNotification, object: nil)
            player.defaultRate = playbackRate
            player.volume = volume
            player.playImmediately(atRate: playbackRate)
            isPlaying = true
            updateNowPlayingInfo()
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func stop() {
        tearDownCurrentPlayer()
        currentSurahNumber = nil
        currentPlayingAyah = nil
        currentSurahTitle = ""
        currentSurahArabic = ""
        isPlaying = false
        isBuffering = false
        currentTime = 0
        duration = 0
        playbackError = nil
        activeTimings = []
        pendingSeekAyah = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func seek(to seconds: TimeInterval) {
        guard let player else { return }
        let clamped = max(0, min(seconds, max(duration, 1)))
        let target = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: target) { [weak self] _ in
            Task { @MainActor in
                self?.currentTime = clamped
                self?.updateCurrentPlayingAyah(at: clamped)
                self?.updateNowPlayingInfo()
            }
        }
    }

    func seekToAyah(_ ayahNumber: Int) {
        guard let match = activeTimings.first(where: { $0.ayah == ayahNumber }) else {
            pendingSeekAyah = ayahNumber
            return
        }
        pendingSeekAyah = nil
        seek(to: match.startSeconds)
    }

    func skipForward(seconds: TimeInterval = 15) {
        seek(to: currentTime + seconds)
    }

    func skipBackward(seconds: TimeInterval = 15) {
        seek(to: currentTime - seconds)
    }

    func playNextSurah() {
        guard let current = currentSurahNumber, current < 114 else { return }
        let next = current + 1
        let meta = surahLookup[next]
        startPlaying(
            surahNumber: next,
            startAyah: 1,
            englishName: meta?.english ?? "Surah \(next)",
            arabicName: meta?.arabic ?? "",
            reciter: selectedReciter
        )
    }

    func playPreviousSurah() {
        guard let current = currentSurahNumber else { return }
        if currentTime > 4 {
            seek(to: 0)
            return
        }
        guard current > 1 else {
            seek(to: 0)
            return
        }
        let prev = current - 1
        let meta = surahLookup[prev]
        startPlaying(
            surahNumber: prev,
            startAyah: 1,
            englishName: meta?.english ?? "Surah \(prev)",
            arabicName: meta?.arabic ?? "",
            reciter: selectedReciter
        )
    }

    /// Called when the app enters background; pauses only if the user disabled Background Audio.
    func handleScenePhaseChanged(isBackground: Bool) {
        if isBackground && !backgroundAudioEnabled && isPlaying {
            pause()
        }
    }

    // MARK: - Internal Playback Setup

    private func startPlaying(
        surahNumber: Int,
        startAyah: Int? = nil,
        englishName: String,
        arabicName: String,
        reciter: QuranReciter
    ) {
        tearDownCurrentPlayer()
        configureAudioSession()
        NotificationCenter.default.post(name: Self.quranAudioWillStartNotification, object: nil)

        currentSurahNumber = surahNumber
        currentPlayingAyah = max(1, startAyah ?? 1)
        currentSurahTitle = englishName
        currentSurahArabic = arabicName
        currentTime = 0
        duration = 0
        playbackError = nil
        isBuffering = true
        activeTimings = []
        pendingSeekAyah = (startAyah ?? 1) > 1 ? startAyah : nil

        loadOrFetchTimings(for: reciter, surahNumber: surahNumber)

        let localURL = localFileURL(for: reciter, surahNumber: surahNumber)
        let sourceURL = FileManager.default.fileExists(atPath: localURL.path)
            ? localURL
            : reciter.audioURL(forSurah: surahNumber)

        let item = AVPlayerItem(url: sourceURL)
        item.audioTimePitchAlgorithm = .timeDomain
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = true
        newPlayer.defaultRate = playbackRate
        newPlayer.volume = volume
        self.player = newPlayer

        itemStatusObserver = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch observedItem.status {
                case .readyToPlay:
                    self.isBuffering = false
                    let dur = observedItem.duration.seconds
                    if dur.isFinite && dur > 0 {
                        self.duration = dur
                        if self.activeTimings.isEmpty {
                            self.activeTimings = self.fallbackEstimatedTimings(for: surahNumber, duration: dur)
                        }
                        if let pending = self.pendingSeekAyah,
                           let match = self.activeTimings.first(where: { $0.ayah == pending }) {
                            self.pendingSeekAyah = nil
                            self.seek(to: match.startSeconds)
                        }
                    }
                    self.updateNowPlayingInfo()
                case .failed:
                    self.isBuffering = false
                    self.isPlaying = false
                    self.playbackError = "Unable to stream recitation. Check your internet connection or download offline."
                default:
                    break
                }
            }
        }

        // 0.15s interval for crisp, real-time ayah highlighting, repeat-ayah, & auto-scroll sync
        let interval = CMTime(seconds: 0.15, preferredTimescale: 600)
        timeObserverToken = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let secs = time.seconds
                if secs.isFinite && secs >= 0 {
                    // Handle Repeat Ayah cleanly right before crossing into the next ayah
                    if self.repeatMode == .repeatAyah,
                       let activeAyah = self.currentPlayingAyah,
                       let timing = self.activeTimings.first(where: { $0.ayah == activeAyah }),
                       timing.endSeconds > timing.startSeconds + 0.3,
                       secs >= timing.endSeconds - 0.14 {
                        self.seek(to: timing.startSeconds)
                        return
                    }
                    self.currentTime = secs
                    self.updateCurrentPlayingAyah(at: secs)
                }
                if let dur = self.player?.currentItem?.duration.seconds, dur.isFinite && dur > 0 {
                    self.duration = dur
                    if self.activeTimings.isEmpty {
                        self.activeTimings = self.fallbackEstimatedTimings(for: surahNumber, duration: dur)
                    }
                }
                if self.isBuffering && secs > 0.05 {
                    self.isBuffering = false
                }
            }
        }

        playbackEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.repeatMode == .repeatSurah {
                    self.seek(to: 0)
                    self.player?.playImmediately(atRate: self.playbackRate)
                    self.isPlaying = true
                    self.updateNowPlayingInfo()
                } else if self.autoAdvanceNextSurah, let current = self.currentSurahNumber, current < 114 {
                    self.playNextSurah()
                } else {
                    self.isPlaying = false
                    self.currentTime = 0
                    self.currentPlayingAyah = nil
                    self.updateNowPlayingInfo()
                }
            }
        }

        newPlayer.playImmediately(atRate: playbackRate)
        isPlaying = true
        updateNowPlayingInfo()
    }

    private func tearDownCurrentPlayer() {
        timingFetchTask?.cancel()
        timingFetchTask = nil
        if let token = timeObserverToken, let existingPlayer = player {
            existingPlayer.removeTimeObserver(token)
        }
        timeObserverToken = nil
        itemStatusObserver?.invalidate()
        itemStatusObserver = nil
        if let observer = playbackEndObserver {
            NotificationCenter.default.removeObserver(observer)
            playbackEndObserver = nil
        }
        player?.pause()
        player = nil
    }

    // MARK: - Millisecond Ayah Timing Sync (Quran.com QDC API + Offline Disk Cache + Weighted Fallback)

    private struct QDCChapterRecitationResponse: Decodable {
        struct AudioFile: Decodable {
            struct TimestampEntry: Decodable {
                let verse_key: String
                let timestamp_from: Double
                let timestamp_to: Double
            }
            let timestamps: [TimestampEntry]?
        }
        let audio_file: AudioFile?
    }

    private func localTimingsURL(for reciter: QuranReciter, surahNumber: Int) -> URL {
        let filename = String(format: "%03d_timings.json", surahNumber)
        return reciterDirectory(for: reciter).appendingPathComponent(filename)
    }

    private func loadOrFetchTimings(for reciter: QuranReciter, surahNumber: Int) {
        let cacheURL = localTimingsURL(for: reciter, surahNumber: surahNumber)
        if let data = try? Data(contentsOf: cacheURL),
           let cached = try? JSONDecoder().decode([QuranAyahTiming].self, from: data),
           !cached.isEmpty {
            activeTimings = cached
            if let pending = pendingSeekAyah,
               let match = cached.first(where: { $0.ayah == pending }),
               player?.currentItem?.status == .readyToPlay {
                pendingSeekAyah = nil
                seek(to: match.startSeconds)
            }
            return
        }

        guard let qdcId = reciter.qdcReciterId else { return }

        timingFetchTask?.cancel()
        timingFetchTask = Task.detached(priority: .userInitiated) { [cacheURL] in
            guard let fetched = await Self.fetchQDCTimings(qdcReciterId: qdcId, surahNumber: surahNumber),
                  !fetched.isEmpty else { return }

            if let encoded = try? JSONEncoder().encode(fetched) {
                try? encoded.write(to: cacheURL, options: .atomic)
            }

            await MainActor.run { [weak self] in
                guard let self,
                      self.currentSurahNumber == surahNumber,
                      self.selectedReciter == reciter else { return }
                self.activeTimings = fetched
                if let pending = self.pendingSeekAyah,
                   let match = fetched.first(where: { $0.ayah == pending }) {
                    self.pendingSeekAyah = nil
                    self.seek(to: match.startSeconds)
                } else {
                    self.updateCurrentPlayingAyah(at: self.currentTime)
                }
            }
        }
    }

    nonisolated private static func fetchQDCTimings(qdcReciterId: Int, surahNumber: Int) async -> [QuranAyahTiming]? {
        guard let url = URL(string: "https://api.quran.com/api/v4/chapter_recitations/\(qdcReciterId)/\(surahNumber)?segments=true") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("PrayerQiblaApp/1.0", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(QDCChapterRecitationResponse.self, from: data),
              let entries = decoded.audio_file?.timestamps else {
            return nil
        }

        var result: [QuranAyahTiming] = []
        result.reserveCapacity(entries.count)
        for entry in entries {
            let parts = entry.verse_key.split(separator: ":")
            if parts.count == 2, let ayahNum = Int(parts[1]) {
                result.append(
                    QuranAyahTiming(
                        ayah: ayahNum,
                        startSeconds: entry.timestamp_from / 1000.0,
                        endSeconds: entry.timestamp_to / 1000.0
                    )
                )
            }
        }
        return result.sorted { $0.ayah < $1.ayah }
    }

    private func fallbackEstimatedTimings(for surahNumber: Int, duration: Double) -> [QuranAyahTiming] {
        guard duration > 0, let lengths = surahAyahLengths[surahNumber], !lengths.isEmpty else { return [] }
        let introOffset: Double = (surahNumber != 1 && surahNumber != 9 && duration > 8) ? min(4.5, duration * 0.08) : 0
        let usable = max(1, duration - introOffset)
        let totalWeight = Double(lengths.reduce(0, +))
        guard totalWeight > 0 else { return [] }

        var cursor = introOffset
        var result: [QuranAyahTiming] = []
        result.reserveCapacity(lengths.count)
        for (idx, len) in lengths.enumerated() {
            let span = usable * (Double(len) / totalWeight)
            result.append(QuranAyahTiming(ayah: idx + 1, startSeconds: cursor, endSeconds: cursor + span))
            cursor += span
        }
        return result
    }

    private func updateCurrentPlayingAyah(at seconds: TimeInterval) {
        guard !activeTimings.isEmpty else { return }
        // Binary search for the ayah covering `seconds`
        var lo = 0
        var hi = activeTimings.count - 1
        var matched = activeTimings[0].ayah

        while lo <= hi {
            let mid = (lo + hi) / 2
            let t = activeTimings[mid]
            if seconds < t.startSeconds {
                hi = mid - 1
            } else if seconds >= t.endSeconds {
                matched = t.ayah
                lo = mid + 1
            } else {
                matched = t.ayah
                break
            }
        }

        if currentPlayingAyah != matched {
            currentPlayingAyah = matched
        }
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.allowAirPlay, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            // Keep default session if configuration fails
        }
    }

    // MARK: - Lock Screen / Control Center / AirPods Integration

    private func setupRemoteCommandCenter() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if let self, !self.isPlaying {
                    self.togglePlayPause()
                }
            }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.pause()
            }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.togglePlayPause()
            }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.playNextSurah()
            }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.playPreviousSurah()
            }
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in
                self?.seek(to: posEvent.positionTime)
            }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard let surahNum = currentSurahNumber else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: "\(surahNum). \(currentSurahTitle)",
            MPMediaItemPropertyArtist: selectedReciter.displayName,
            MPMediaItemPropertyAlbumTitle: "Holy Quran",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackRate) : 0.0
        ]
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MARK: - Offline Surah Download Manager

    private var baseAudioDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("QuranAudio", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private func reciterDirectory(for reciter: QuranReciter) -> URL {
        let dir = baseAudioDirectory.appendingPathComponent(reciter.rawValue, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func localFileURL(for reciter: QuranReciter, surahNumber: Int) -> URL {
        let filename = String(format: "%03d.mp3", surahNumber)
        return reciterDirectory(for: reciter).appendingPathComponent(filename)
    }

    func downloadKey(for reciter: QuranReciter, surahNumber: Int) -> String {
        "\(reciter.rawValue)_\(surahNumber)"
    }

    func isDownloaded(surahNumber: Int, reciter: QuranReciter? = nil) -> Bool {
        let target = reciter ?? selectedReciter
        return FileManager.default.fileExists(atPath: localFileURL(for: target, surahNumber: surahNumber).path)
    }

    func downloadProgress(for surahNumber: Int, reciter: QuranReciter? = nil) -> Double? {
        let target = reciter ?? selectedReciter
        return downloadProgressByKey[downloadKey(for: target, surahNumber: surahNumber)]
    }

    func isQueuedForDownload(surahNumber: Int, reciter: QuranReciter? = nil) -> Bool {
        let target = reciter ?? selectedReciter
        return queuedDownloadKeys.contains(downloadKey(for: target, surahNumber: surahNumber))
    }

    func downloadSurah(_ surahNumber: Int, reciter: QuranReciter? = nil) {
        let target = reciter ?? selectedReciter
        guard !isDownloaded(surahNumber: surahNumber, reciter: target) else { return }
        let key = downloadKey(for: target, surahNumber: surahNumber)
        guard activeTasksByKey[key] == nil, !queuedDownloadKeys.contains(key) else { return }

        if activeTasksByKey.count >= maxConcurrentDownloads {
            downloadQueue.append((target, surahNumber, key))
            queuedDownloadKeys.insert(key)
            return
        }

        startDownloadTask(surahNumber: surahNumber, reciter: target, key: key)
    }

    func downloadBatch(_ surahNumbers: [Int], reciter: QuranReciter? = nil) {
        let target = reciter ?? selectedReciter
        for n in surahNumbers {
            downloadSurah(n, reciter: target)
        }
    }

    func downloadAllSurahs(reciter: QuranReciter? = nil) {
        downloadBatch(Array(1...114), reciter: reciter)
    }

    func cancelAllDownloads() {
        downloadQueue.removeAll()
        queuedDownloadKeys.removeAll()
        for (_, task) in activeTasksByKey {
            task.cancel()
        }
        activeTasksByKey.removeAll()
        taskKeyByIdentifier.removeAll()
        downloadProgressByKey.removeAll()
    }

    private func startDownloadTask(surahNumber: Int, reciter: QuranReciter, key: String) {
        let url = reciter.audioURL(forSurah: surahNumber)
        let task = downloadSession.downloadTask(with: url)
        activeTasksByKey[key] = task
        taskKeyByIdentifier[task.taskIdentifier] = (reciter, surahNumber, key)
        downloadProgressByKey[key] = 0.01
        task.resume()

        // Also cache millisecond ayah timings offline so airplane-mode playback highlights & auto-scrolls!
        if let qdcId = reciter.qdcReciterId {
            let cacheURL = localTimingsURL(for: reciter, surahNumber: surahNumber)
            if !FileManager.default.fileExists(atPath: cacheURL.path) {
                Task.detached(priority: .utility) {
                    if let fetched = await Self.fetchQDCTimings(qdcReciterId: qdcId, surahNumber: surahNumber),
                       !fetched.isEmpty,
                       let encoded = try? JSONEncoder().encode(fetched) {
                        try? encoded.write(to: cacheURL, options: .atomic)
                    }
                }
            }
        }
    }

    private func pumpDownloadQueue() {
        while activeTasksByKey.count < maxConcurrentDownloads, !downloadQueue.isEmpty {
            let next = downloadQueue.removeFirst()
            queuedDownloadKeys.remove(next.key)
            guard !isDownloaded(surahNumber: next.surah, reciter: next.reciter),
                  activeTasksByKey[next.key] == nil else {
                continue
            }
            startDownloadTask(surahNumber: next.surah, reciter: next.reciter, key: next.key)
        }
    }

    func cancelDownload(surahNumber: Int, reciter: QuranReciter? = nil) {
        let target = reciter ?? selectedReciter
        let key = downloadKey(for: target, surahNumber: surahNumber)
        if queuedDownloadKeys.remove(key) != nil {
            downloadQueue.removeAll { $0.key == key }
        }
        if let task = activeTasksByKey.removeValue(forKey: key) {
            taskKeyByIdentifier.removeValue(forKey: task.taskIdentifier)
            task.cancel()
        }
        downloadProgressByKey.removeValue(forKey: key)
        pumpDownloadQueue()
    }

    func deleteDownloadedSurah(_ surahNumber: Int, reciter: QuranReciter? = nil) {
        let target = reciter ?? selectedReciter
        let url = localFileURL(for: target, surahNumber: surahNumber)
        try? FileManager.default.removeItem(at: url)
        refreshDownloadedIndex()
    }

    func deleteAllDownloads(for reciter: QuranReciter? = nil) {
        if let reciter {
            let dir = reciterDirectory(for: reciter)
            try? FileManager.default.removeItem(at: dir)
        } else {
            try? FileManager.default.removeItem(at: baseAudioDirectory)
        }
        refreshDownloadedIndex()
    }

    func downloadedBytes(for reciter: QuranReciter) -> Int64 {
        let dir = reciterDirectory(for: reciter)
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey]
        )) ?? []
        return urls.reduce(Int64(0)) { partial, url in
            guard url.pathExtension == "mp3" else { return partial }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return partial + Int64(size)
        }
    }

    func refreshDownloadedIndex() {
        let dir = reciterDirectory(for: selectedReciter)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        var set = Set<Int>()
        for name in files where name.hasSuffix(".mp3") {
            let stem = String(name.dropLast(4))
            if let num = Int(stem) {
                set.insert(num)
            }
        }
        downloadedSurahs = set

        var total: Int64 = 0
        for rec in QuranReciter.allCases {
            total += downloadedBytes(for: rec)
        }
        totalDownloadedBytes = total
    }

    static func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let hrs = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }

    private static let byteCountFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB, .useKB]
        formatter.countStyle = .file
        return formatter
    }()

    static func formatBytes(_ bytes: Int64) -> String {
        byteCountFormatter.string(fromByteCount: bytes)
    }
}

// MARK: - URLSessionDownloadDelegate

extension QuranAudioManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let taskID = downloadTask.taskIdentifier
        let progress: Double = totalBytesExpectedToWrite > 0
            ? min(0.99, max(0.01, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
            : 0.25

        Task { @MainActor [weak self] in
            guard let self, let info = self.taskKeyByIdentifier[taskID] else { return }
            self.downloadProgressByKey[info.key] = progress
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskID = downloadTask.taskIdentifier
        // Copy temporary file synchronously before URLSession deletes `location` upon return!
        let tempCopy = FileManager.default.temporaryDirectory
            .appendingPathComponent("quran_dl_\(UUID().uuidString).mp3")
        let copiedOK: Bool
        do {
            try FileManager.default.copyItem(at: location, to: tempCopy)
            copiedOK = true
        } catch {
            copiedOK = false
        }

        Task { @MainActor [weak self] in
            guard let self, let info = self.taskKeyByIdentifier.removeValue(forKey: taskID) else {
                try? FileManager.default.removeItem(at: tempCopy)
                return
            }
            self.activeTasksByKey.removeValue(forKey: info.key)
            self.downloadProgressByKey.removeValue(forKey: info.key)

            if copiedOK {
                let dest = self.localFileURL(for: info.reciter, surahNumber: info.surah)
                try? FileManager.default.removeItem(at: dest)
                do {
                    try FileManager.default.moveItem(at: tempCopy, to: dest)
                } catch {
                    try? FileManager.default.removeItem(at: tempCopy)
                }
                self.refreshDownloadedIndex()
            } else {
                try? FileManager.default.removeItem(at: tempCopy)
            }
            self.pumpDownloadQueue()
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard error != nil else { return }
        let taskID = task.taskIdentifier
        Task { @MainActor [weak self] in
            guard let self, let info = self.taskKeyByIdentifier.removeValue(forKey: taskID) else { return }
            self.activeTasksByKey.removeValue(forKey: info.key)
            self.downloadProgressByKey.removeValue(forKey: info.key)
            self.pumpDownloadQueue()
        }
    }
}
