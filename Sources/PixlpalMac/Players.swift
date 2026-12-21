// What Music and Spotify are playing, and their controls, through AppleScript. Only apps already running are asked:
// telling an app that isn't running would open it.
import AppKit

struct Track: Equatable {
    var player: String          // "Music" or "Spotify"
    var playing: Bool
    var title: String
    var artist: String
    var album: String
    var elapsed: Double         // seconds
    var duration: Double        // seconds
}

enum Command: String {
    case toggle, next, previous, volumeUp, volumeDown
}

final class Players {
    private struct Player {
        let name: String
        let bundleId: String
        let durationInMs: Bool   // Spotify gives the track's duration in milliseconds
    }
    private let players = [
        Player(name: "Music", bundleId: "com.apple.Music", durationInMs: false),
        Player(name: "Spotify", bundleId: "com.spotify.client", durationInMs: true),
    ]
    private var lastPlaying: String? = nil
    /// The last AppleScript error, e.g. -1743 when the user hasn't allowed Automation.
    private(set) var lastError: Int? = nil

    private func running(_ p: Player) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: p.bundleId).isEmpty
    }

    private func run(_ source: String) -> NSAppleEventDescriptor? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var error: NSDictionary? = nil
        let result = script.executeAndReturnError(&error)
        if let error = error {
            lastError = error[NSAppleScript.errorNumber] as? Int
            return nil
        }
        lastError = nil
        return result
    }

    private func read(_ p: Player) -> Track? {
        guard running(p) else { return nil }
        // Numbers as whole milliseconds: "as text" would use the Mac's decimal comma in some languages.
        let source = """
        tell application id "\(p.bundleId)"
            if player state is stopped then return "stopped"
            set t to current track
            set d to duration of t
            return (player state as text) & tab & (name of t) & tab & (artist of t) & tab & (album of t) & tab & ¬
                (((player position) * 1000) as integer as text) & tab & ((d * 1000) as integer as text)
        end tell
        """
        guard let text = run(source)?.stringValue, text != "stopped" else { return nil }
        let f = text.components(separatedBy: "\t")
        guard f.count >= 6 else { return nil }
        let duration = (Double(f[5]) ?? 0) / 1000
        return Track(player: p.name, playing: f[0] == "playing", title: f[1], artist: f[2], album: f[3],
                     elapsed: (Double(f[4]) ?? 0) / 1000,
                     duration: p.durationInMs ? duration / 1000 : duration)
    }

    /// The track to show: a player that is playing (the one that last played if both are), else the last one that
    /// played, else any paused one.
    func current() -> Track? {
        let tracks = players.compactMap { read($0) }
        if let playing = tracks.first(where: { $0.playing && $0.player == lastPlaying }) ?? tracks.first(where: { $0.playing }) {
            lastPlaying = playing.player
            return playing
        }
        return tracks.first(where: { $0.player == lastPlaying }) ?? tracks.first
    }

    func perform(_ command: Command, on player: String?) {
        switch command {
        case .volumeUp: stepVolume(+6)
        case .volumeDown: stepVolume(-6)
        default:
            guard let p = players.first(where: { $0.name == player }) ?? players.first(where: { running($0) }),
                  running(p) else { return }
            let verb = command == .toggle ? "playpause" : command == .next ? "next track" : "previous track"
            _ = run("tell application id \"\(p.bundleId)\" to \(verb)")
        }
    }

    /// The Mac's output volume, 0-1, or nil (no volume control, e.g. some USB or HDMI outputs).
    func volume() -> Double? {
        guard let v = run("output volume of (get volume settings)")?.int32Value, v >= 0 else { return nil }
        return Double(v) / 100
    }

    private func stepVolume(_ step: Int) {
        guard let v = volume() else { return }
        let next = max(0, min(100, Int(v * 100 + 0.5) + step))
        _ = run("set volume output volume \(next)")
    }
}
