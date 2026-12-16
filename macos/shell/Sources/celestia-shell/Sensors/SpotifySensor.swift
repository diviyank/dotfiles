import AppKit
import Darwin
import ShellCore

/// Follows `spotify_player`: its event hook posts `spotifyPlayerEventName`, and its CLI reports and controls playback.
@MainActor
final class SpotifySensor: NSObject, ObservableObject {
    enum State: Equatable {
        case notRunning
        case playing(SpotifyTrack)
        case paused(SpotifyTrack)

        var track: SpotifyTrack? {
            switch self {
            case .playing(let track), .paused(let track): track
            case .notRunning: nil
            }
        }
    }

    @Published private(set) var state: State = .notRunning
    @Published private(set) var artwork: NSImage?
    @Published private(set) var measuredAt = Date()

    private static let event = Notification.Name(spotifyPlayerEventName)
    private static let livenessInterval: TimeInterval = 5
    private static let ticksPerRefresh = 6
    private static let settleDelay: TimeInterval = 1.5
    private static let controlEchoDelay: TimeInterval = 0.5
    nonisolated private static let commandTimeout: TimeInterval = 5
    nonisolated private static let artworkPixels = 128
    nonisolated private static let executable = ["/opt/homebrew/bin", "/usr/local/bin"]
        .map { URL(fileURLWithPath: $0).appendingPathComponent(spotifyPlayerProcessName) }
        .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    private static let queue = DispatchQueue(label: "local.celestia.shell.spotify", qos: .userInitiated)

    private var isObserving = false
    private var livenessTimer: Timer?
    private var ticks = 0
    private var artworkTrackID: String?

    func start() {
        guard !isObserving else { return }
        isObserving = true
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(playerEvent(_:)), name: Self.event, object: nil, suspensionBehavior: .deliverImmediately
        )
        livenessTimer = Timer.scheduledTimer(withTimeInterval: Self.livenessInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        refresh()
    }

    func stop() {
        DistributedNotificationCenter.default().removeObserver(self, name: Self.event, object: nil)
        livenessTimer?.invalidate()
        livenessTimer = nil
        isObserving = false
        artwork = nil
        artworkTrackID = nil
    }

    func previous() { control("previous") }
    func playPause() { control("play-pause") }
    func next() { control("next") }

    /// The hook only fires for audio played by spotify_player itself, so a slow refresh also catches
    /// playback driven from other Spotify Connect devices, and the timer notices when the player quits.
    private func tick() {
        ticks += 1
        guard Self.isPlayerRunning() else {
            if state != .notRunning { apply(nil) }
            return
        }
        if state == .notRunning || ticks % Self.ticksPerRefresh == 0 { refresh() }
    }

    @objc private func playerEvent(_ note: Notification) {
        guard let event = parseSpotifyPlayerEvent(note.userInfo?["args"] as? [String] ?? []) else { return }
        switch event {
        case .playing(let id, let position), .paused(let id, let position):
            let isPlaying = if case .playing = event { true } else { false }
            if let track = state.track, track.isSameTrack(as: id) {
                setState(track.with(isPlaying: isPlaying, position: position))
            } else {
                refresh(expecting: id)
            }
        case .changed(let id):
            refresh(expecting: id)
        case .endOfTrack:
            break
        }
    }

    /// Right after a track change the player can still report the previous track, so retry once.
    private func refresh(expecting trackID: String? = nil, retries: Int = 1) {
        Self.queue.async { [weak self] in
            let playback = Self.isPlayerRunning()
                ? Self.run(["get", "key", "playback"]).flatMap(parseSpotifyPlayback)
                : nil
            Task { @MainActor in
                guard let self, self.isObserving else { return }
                if let trackID, retries > 0, playback?.track.isSameTrack(as: trackID) != true {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay) {
                        self.refresh(expecting: trackID, retries: retries - 1)
                    }
                    return
                }
                self.apply(playback)
            }
        }
    }

    private func control(_ command: String) {
        Self.queue.async { [weak self] in
            guard Self.isPlayerRunning() else { return }
            guard Self.run(["playback", command]) != nil else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(Self.controlEchoDelay))
                self?.refresh()
            }
        }
    }

    private func apply(_ playback: SpotifyPlayback?) {
        guard let playback else {
            measuredAt = Date()
            state = .notRunning
            artwork = nil
            artworkTrackID = nil
            return
        }
        setState(playback.track)
        loadArtwork(playback.artworkURL, for: playback.track.id)
    }

    private func setState(_ track: SpotifyTrack) {
        measuredAt = Date()
        state = track.isPlaying ? .playing(track) : .paused(track)
    }

    private func loadArtwork(_ url: URL?, for trackID: String) {
        guard trackID != artworkTrackID else { return }
        artworkTrackID = trackID
        artwork = nil
        guard let url else { return }
        Task { @MainActor [weak self] in
            let thumbnail = await Task.detached(priority: .utility) { () -> CGImage? in
                guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
                return Self.thumbnail(data)
            }.value
            guard let thumbnail, let self, self.artworkTrackID == trackID, self.isObserving else { return }
            self.artwork = NSImage(cgImage: thumbnail, size: NSSize(width: Self.artworkPixels / 2, height: Self.artworkPixels / 2))
        }
    }

    nonisolated private static func run(_ arguments: [String]) -> Data? {
        guard let executable else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let watchdog = DispatchWorkItem { process.terminate() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + commandTimeout, execute: watchdog)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()
        return process.terminationStatus == 0 ? data : nil
    }

    /// Without a running player, the CLI would open its own Spotify session instead of asking the app.
    nonisolated private static func isPlayerRunning() -> Bool {
        let capacity = proc_listallpids(nil, 0)
        guard capacity > 0 else { return false }
        var pids = [pid_t](repeating: 0, count: Int(capacity) * 2)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var name = [CChar](repeating: 0, count: Int(MAXCOMLEN) * 2 + 1)
        let ownPID = getpid()
        return pids.prefix(Int(max(count, 0))).contains { pid in
            pid > 0 && pid != ownPID
                && proc_name(pid, &name, UInt32(name.count)) > 0
                && String(cString: name) == spotifyPlayerProcessName
        }
    }

    nonisolated private static func thumbnail(_ data: Data) -> CGImage? {
        guard let source = NSBitmapImageRep(data: data)?.cgImage,
              let context = CGContext(
                data: nil, width: artworkPixels, height: artworkPixels, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: artworkPixels, height: artworkPixels))
        return context.makeImage()
    }
}
