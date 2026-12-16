import Foundation

public struct SpotifyTrack: Equatable, Sendable {
    public let id: String
    public let title: String
    public let artist: String
    public let isPlaying: Bool
    public let position: Double
    public let duration: Double

    public init(id: String, title: String, artist: String, isPlaying: Bool, position: Double, duration: Double) {
        self.id = id
        self.title = title
        self.artist = artist
        self.isPlaying = isPlaying
        self.position = position
        self.duration = duration
    }

    public func with(isPlaying: Bool, position: Double) -> SpotifyTrack {
        SpotifyTrack(id: id, title: title, artist: artist, isPlaying: isPlaying, position: position, duration: duration)
    }

    public func isSameTrack(as otherID: String) -> Bool {
        spotifyBaseID(id) == spotifyBaseID(otherID)
    }
}

public struct SpotifyPlayback: Equatable, Sendable {
    public let track: SpotifyTrack
    public let artworkURL: URL?
}

public enum SpotifyPlayerEvent: Equatable, Sendable {
    case changed(trackID: String)
    case playing(trackID: String, position: Double)
    case paused(trackID: String, position: Double)
    case endOfTrack(trackID: String)
}

public let spotifyPlayerProcessName = "spotify_player"
public let spotifyPlayerEventName = "local.celestia.shell.spotify-player"

private let preferredArtworkWidth = 128

/// Accepts both `spotify:track:<id>` URIs and bare ids.
public func spotifyBaseID(_ id: String) -> String {
    id.split(separator: ":").last.map(String.init) ?? id
}

/// Parses the arguments `spotify_player` passes to its `player_event_hook_command`.
public func parseSpotifyPlayerEvent(_ args: [String]) -> SpotifyPlayerEvent? {
    guard args.count >= 2 else { return nil }
    let trackID = args[1]
    let position = args.count >= 3 ? (Double(args[2]) ?? 0) / 1000 : 0
    switch args[0] {
    case "Changed": return .changed(trackID: trackID)
    case "Playing": return .playing(trackID: trackID, position: position)
    case "Paused": return .paused(trackID: trackID, position: position)
    case "EndOfTrack": return .endOfTrack(trackID: trackID)
    default: return nil
    }
}

/// Parses `spotify_player get key playback`, which prints a Web API CurrentPlaybackContext or `null`.
public func parseSpotifyPlayback(_ data: Data) -> SpotifyPlayback? {
    guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          let item = root["item"] as? [String: Any],
          let id = item["id"] as? String ?? item["uri"] as? String
    else { return nil }
    let artists = (item["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
    let show = (item["show"] as? [String: Any])?["name"] as? String
    let album = item["album"] as? [String: Any]
    let images = (album?["images"] ?? item["images"]) as? [[String: Any]] ?? []
    let track = SpotifyTrack(
        id: id,
        title: item["name"] as? String ?? "",
        artist: artists.isEmpty ? show ?? "" : artists.joined(separator: ", "),
        isPlaying: root["is_playing"] as? Bool ?? false,
        position: ((root["progress_ms"] as? NSNumber)?.doubleValue ?? 0) / 1000,
        duration: ((item["duration_ms"] as? NSNumber)?.doubleValue ?? 0) / 1000
    )
    return SpotifyPlayback(track: track, artworkURL: smallestArtwork(images))
}

private func smallestArtwork(_ images: [[String: Any]]) -> URL? {
    let sized = images.compactMap { image -> (width: Int, url: URL)? in
        guard let url = (image["url"] as? String).flatMap(URL.init(string:)) else { return nil }
        return ((image["width"] as? NSNumber)?.intValue ?? 0, url)
    }
    let largeEnough = sized.filter { $0.width >= preferredArtworkWidth }.min { $0.width < $1.width }
    return (largeEnough ?? sized.max { $0.width < $1.width })?.url
}
