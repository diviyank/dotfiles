import Foundation
import Testing
@testable import ShellCore

private let playbackJSON = """
{
  "is_playing": true,
  "progress_ms": 42500,
  "item": {
    "id": "abc",
    "name": "Song",
    "duration_ms": 215000,
    "artists": [{"name": "Band"}, {"name": "Guest"}],
    "album": {"images": [
      {"url": "https://i.scdn.co/640", "width": 640, "height": 640},
      {"url": "https://i.scdn.co/300", "width": 300, "height": 300},
      {"url": "https://i.scdn.co/64", "width": 64, "height": 64}
    ]}
  }
}
"""

@Test func parsesPlayback() {
    let playback = parseSpotifyPlayback(Data(playbackJSON.utf8))
    #expect(playback?.track == SpotifyTrack(id: "abc", title: "Song", artist: "Band, Guest", isPlaying: true, position: 42.5, duration: 215.0))
    #expect(playback?.artworkURL == URL(string: "https://i.scdn.co/300"))
}

@Test func parsesPausedPlayback() {
    let paused = playbackJSON.replacingOccurrences(of: "\"is_playing\": true", with: "\"is_playing\": false")
    #expect(parseSpotifyPlayback(Data(paused.utf8))?.track.isPlaying == false)
}

@Test func parsesEpisodeArtistFromShow() {
    let episode = #"{"is_playing": true, "item": {"id": "ep", "name": "Talk", "show": {"name": "Pod"}, "images": [{"url": "https://i.scdn.co/ep", "width": 640}]}}"#
    let playback = parseSpotifyPlayback(Data(episode.utf8))
    #expect(playback?.track.artist == "Pod")
    #expect(playback?.artworkURL == URL(string: "https://i.scdn.co/ep"))
}

@Test func nothingPlayingIsNil() {
    #expect(parseSpotifyPlayback(Data("null".utf8)) == nil)
    #expect(parseSpotifyPlayback(Data(#"{"is_playing": false, "item": null}"#.utf8)) == nil)
    #expect(parseSpotifyPlayback(Data("not json".utf8)) == nil)
}

@Test func parsesPlayerEvents() {
    #expect(parseSpotifyPlayerEvent(["Changed", "abc"]) == .changed(trackID: "abc"))
    #expect(parseSpotifyPlayerEvent(["Playing", "abc", "1500"]) == .playing(trackID: "abc", position: 1.5))
    #expect(parseSpotifyPlayerEvent(["Paused", "abc", "0"]) == .paused(trackID: "abc", position: 0))
    #expect(parseSpotifyPlayerEvent(["EndOfTrack", "abc"]) == .endOfTrack(trackID: "abc"))
    #expect(parseSpotifyPlayerEvent(["Seeked", "abc"]) == nil)
    #expect(parseSpotifyPlayerEvent(["Changed"]) == nil)
}

@Test func matchesTrackIDsAcrossURIAndBareForms() {
    let track = SpotifyTrack(id: "abc", title: "", artist: "", isPlaying: true, position: 0, duration: 1)
    #expect(track.isSameTrack(as: "spotify:track:abc"))
    #expect(!track.isSameTrack(as: "spotify:track:xyz"))
}

@Test func updatesPlayStateKeepingMetadata() {
    let track = SpotifyTrack(id: "abc", title: "Song", artist: "Band", isPlaying: true, position: 3, duration: 200)
    #expect(track.with(isPlaying: false, position: 10) == SpotifyTrack(id: "abc", title: "Song", artist: "Band", isPlaying: false, position: 10, duration: 200))
}
