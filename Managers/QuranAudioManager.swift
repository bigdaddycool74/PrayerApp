import Foundation
import AVFoundation
import MediaPlayer
import Combine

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

    @Published private(set) var currentSurahNumber: Int?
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
    /// Total bytes cached on disk across all reciters.
    @Published private(set) var totalDownloadedBytes: Int64 = 0

    // MARK: - Notification Name for Audio Session Coordination

    static let quranAudioWillStartNotification = Notification.Name("PrayerApp.QuranAudioWillStart")
    static let athanPreviewWillStartNotification = Notification.Name("PrayerApp.AthanPreviewWillStart")

    // MARK: - Private Properties

    private let selectedReciterKey = "quran_selected_reciter_v1"
    private let backgroundAudioKey = "quran_background_audio_v1"

    private var player: AVPlayer?
    private var timeObserverToken: Any?
    private var itemStatusObserver: NSKeyValueObservation?
    private var playbackEndObserver: NSObjectProtocol?
    private var athanObserver: NSObjectProtocol?
    private var surahLookup: [Int: (english: String, arabic: String)] = [:]

    private lazy var downloadSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private var activeTasksByKey: [String: URLSessionDownloadTask] = [:]
    private var taskKeyByIdentifier: [Int: (reciter: QuranReciter, surah: Int, key: String)] = [:]

    // MARK: - Initialization

    override init() {
        let savedReciter = UserDefaults.standard.string(forKey: selectedReciterKey) ?? QuranReciter.mishary.rawValue
        self.selectedReciter = QuranReciter(rawValue: savedReciter) ?? .mishary

        if UserDefaults.standard.object(forKey: backgroundAudioKey) == nil {
            self.backgroundAudioEnabled = true
        } else {
            self.backgroundAudioEnabled = UserDefaults.standard.bool(forKey: backgroundAudioKey)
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
        for s in surahs {
            map[s.number] = (s.englishName, s.arabicName)
        }
        surahLookup = map
    }

    // MARK: - Playback Controls

    func play(surahNumber: Int, englishName: String? = nil, arabicName: String? = nil) {
        let clamped = max(1, min(114, surahNumber))
        let meta = surahLookup[clamped]
        let title = englishName ?? meta?.english ?? "Surah \(clamped)"
        let arabic = arabicName ?? meta?.arabic ?? ""

        // If tapping the currently loaded surah, just toggle play/pause
        if currentSurahNumber == clamped, player != nil {
            togglePlayPause()
            return
        }

        startPlaying(surahNumber: clamped, englishName: title, arabicName: arabic, reciter: selectedReciter)
    }

    func switchReciter(_ reciter: QuranReciter) {
        let wasPlaying = isPlaying
        let activeSurah = currentSurahNumber
        selectedReciter = reciter
        if let activeSurah, wasPlaying {
            startPlaying(
                surahNumber: activeSurah,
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
            player.play()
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
        currentSurahTitle = ""
        currentSurahArabic = ""
        isPlaying = false
        isBuffering = false
        currentTime = 0
        duration = 0
        playbackError = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func seek(to seconds: TimeInterval) {
        guard let player else { return }
        let clamped = max(0, min(seconds, max(duration, 1)))
        let target = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: target) { [weak self] _ in
            Task { @MainActor in
                self?.currentTime = clamped
                self?.updateNowPlayingInfo()
            }
        }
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

    private func startPlaying(surahNumber: Int, englishName: String, arabicName: String, reciter: QuranReciter) {
        tearDownCurrentPlayer()
        configureAudioSession()
        NotificationCenter.default.post(name: Self.quranAudioWillStartNotification, object: nil)

        currentSurahNumber = surahNumber
        currentSurahTitle = englishName
        currentSurahArabic = arabicName
        currentTime = 0
        duration = 0
        playbackError = nil
        isBuffering = true

        let localURL = localFileURL(for: reciter, surahNumber: surahNumber)
        let sourceURL = FileManager.default.fileExists(atPath: localURL.path)
            ? localURL
            : reciter.audioURL(forSurah: surahNumber)

        let item = AVPlayerItem(url: sourceURL)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = true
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

        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserverToken = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let secs = time.seconds
                if secs.isFinite && secs >= 0 {
                    self.currentTime = secs
                }
                if let dur = self.player?.currentItem?.duration.seconds, dur.isFinite && dur > 0 {
                    self.duration = dur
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
                if let current = self.currentSurahNumber, current < 114 {
                    self.playNextSurah()
                } else {
                    self.isPlaying = false
                    self.currentTime = 0
                    self.updateNowPlayingInfo()
                }
            }
        }

        newPlayer.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    private func tearDownCurrentPlayer() {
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
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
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

    func downloadSurah(_ surahNumber: Int, reciter: QuranReciter? = nil) {
        let target = reciter ?? selectedReciter
        guard !isDownloaded(surahNumber: surahNumber, reciter: target) else { return }
        let key = downloadKey(for: target, surahNumber: surahNumber)
        guard activeTasksByKey[key] == nil else { return }

        let url = target.audioURL(forSurah: surahNumber)
        let task = downloadSession.downloadTask(with: url)
        activeTasksByKey[key] = task
        taskKeyByIdentifier[task.taskIdentifier] = (target, surahNumber, key)
        downloadProgressByKey[key] = 0.01
        task.resume()
    }

    func cancelDownload(surahNumber: Int, reciter: QuranReciter? = nil) {
        let target = reciter ?? selectedReciter
        let key = downloadKey(for: target, surahNumber: surahNumber)
        if let task = activeTasksByKey.removeValue(forKey: key) {
            taskKeyByIdentifier.removeValue(forKey: task.taskIdentifier)
            task.cancel()
        }
        downloadProgressByKey.removeValue(forKey: key)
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

    func downloadedCount(for reciter: QuranReciter) -> Int {
        let dir = reciterDirectory(for: reciter)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return files.filter { $0.hasSuffix(".mp3") }.count
    }

    func downloadedBytes(for reciter: QuranReciter) -> Int64 {
        let dir = reciterDirectory(for: reciter)
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey]
        )) ?? []
        return urls.reduce(Int64(0)) { partial, url in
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

    static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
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
        }
    }
}
