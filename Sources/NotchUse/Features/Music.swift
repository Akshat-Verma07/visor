import AppKit
import SwiftUI

/// Now-playing info and controls for Apple Music and Spotify, via AppleScript.
/// (The private MediaRemote framework is locked down on recent macOS, so we
/// talk to the players directly. First use asks for Automation permission.)
final class MusicModel: ObservableObject {
    enum Player: String, CaseIterable {
        case spotify = "Spotify"
        case music = "Music"

        var bundleID: String {
            switch self {
            case .spotify: return "com.spotify.client"
            case .music: return "com.apple.Music"
            }
        }

        var isRunning: Bool {
            !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
        }

        var icon: NSImage? {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
            return NSWorkspace.shared.icon(forFile: url.path)
        }
    }

    struct Track: Equatable {
        var title: String
        var artist: String
        var isPlaying: Bool
        var player: Player
    }

    @Published private(set) var track: Track?
    private var timer: Timer?
    private let queue = DispatchQueue(label: "notchuse.music")

    /// Poll every 2s while the notch is open, every 15s otherwise.
    func start(isExpanded: @escaping () -> Bool) {
        refresh()
        var ticks = 0
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            ticks += 1
            if isExpanded() || ticks % 8 == 0 { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func refresh() {
        queue.async { [weak self] in
            let result = Self.query()
            DispatchQueue.main.async {
                if self?.track != result { self?.track = result }
            }
        }
    }

    func send(_ command: String) {
        guard let player = track?.player ?? Player.allCases.first(where: \.isRunning) else { return }
        queue.async { [weak self] in
            _ = Self.osascript("tell application \"\(player.rawValue)\" to \(command)")
            Thread.sleep(forTimeInterval: 0.25)
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    /// Brings the player's window to the front: the one playing, else whichever is
    /// running, else Spotify if installed, else Music.
    func openPlayer() {
        let player = track?.player
            ?? Player.allCases.first(where: \.isRunning)
            ?? Player.allCases.first { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleID) != nil }
        guard let player,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.bundleID) else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if let error { NSLog("NotchUse: could not open \(player.rawValue): \(error)") }
        }
        // An already-running app with no open window needs a reopen to show its main window.
        if player.isRunning {
            DispatchQueue.global().async { _ = Self.osascript("tell application \"\(player.rawValue)\" to reopen") }
        }
    }

    func playPause() { send("playpause") }
    func next() { send("next track") }
    func previous() { send("previous track") }

    // MARK: - AppleScript

    private static func query() -> Track? {
        var paused: Track?
        // Only ask players that are already running, so we never launch them by accident.
        for player in Player.allCases where player.isRunning {
            let script = """
            tell application "\(player.rawValue)"
                if player state is stopped then return ""
                set t to current track
                return (name of t) & "||" & (artist of t) & "||" & (player state as text)
            end tell
            """
            guard let out = osascript(script), !out.isEmpty else { continue }
            let parts = out.components(separatedBy: "||")
            guard parts.count >= 3 else { continue }
            let track = Track(title: parts[0], artist: parts[1],
                              isPlaying: parts[2].contains("playing"), player: player)
            if track.isPlaying { return track }
            paused = paused ?? track
        }
        return paused
    }

    @discardableResult
    private static func osascript(_ source: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do { try process.run() } catch { return nil }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct MusicCard: View {
    @EnvironmentObject var music: MusicModel
    @State private var iconHover = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Button { music.openPlayer() } label: {
                        Group {
                            if let icon = music.track?.player.icon {
                                Image(nsImage: icon).resizable()
                            } else {
                                Image(systemName: "music.note")
                                    .font(.system(size: 22))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .frame(width: 46, height: 46)
                        .scaleEffect(iconHover ? 1.08 : 1)
                        .animation(.easeOut(duration: 0.12), value: iconHover)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { iconHover = $0 }
                    .help("Open \(music.track?.player.rawValue ?? "music player")")

                    VStack(alignment: .leading, spacing: 2) {
                        Text(music.track?.title ?? "Nothing playing")
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text(music.track?.artist ?? "Open Music or Spotify")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }

                Spacer(minLength: 0)

                HStack(spacing: 26) {
                    Spacer()
                    controlButton("backward.fill", size: 15) { music.previous() }
                    controlButton(music.track?.isPlaying == true ? "pause.fill" : "play.fill", size: 22) {
                        music.playPause()
                    }
                    controlButton("forward.fill", size: 15) { music.next() }
                    Spacer()
                }
                .disabled(music.track == nil)
                .opacity(music.track == nil ? 0.35 : 1)
            }
        }
    }

    private func controlButton(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
