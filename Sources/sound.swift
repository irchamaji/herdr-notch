// Notification sounds: which one plays for each kind of alert.
import AppKit

enum Sounds {
    static let none = "None"
    static let blockedKey = "soundBlocked", doneKey = "soundDone", volumeKey = "soundVolume", mutedKey = "soundMuted"
    static let defaults: [String: Any] = [blockedKey: "Submarine", doneKey: "Glass", volumeKey: 0.7]

    // Your own files in ~/Library/Sounds come first, then the ones macOS ships.
    static let files: [(name: String, url: URL)] = {
        let folders = [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Sounds"),
                       URL(fileURLWithPath: "/System/Library/Sounds")]
        var seen = Set<String>(), found: [(String, URL)] = []
        for folder in folders {
            let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
            where ["aiff", "aif", "wav", "mp3", "m4a", "caf"].contains(url.pathExtension.lowercased()) {
                let name = url.deletingPathExtension().lastPathComponent
                if seen.insert(name).inserted { found.append((name, url)) }
            }
        }
        return found
    }()

    private static var playing: NSSound?

    static func play(_ name: String) {
        playing?.stop()
        guard let url = files.first(where: { $0.name == name })?.url,
              let sound = NSSound(contentsOf: url, byReference: true) else { return }
        sound.volume = Float(UserDefaults.standard.double(forKey: volumeKey))
        sound.play()
        playing = sound
    }

    // Mute silences real alerts; a preview was asked for, so it still sounds.
    static func play(for alert: Alert) {
        guard alert.preview || !UserDefaults.standard.bool(forKey: mutedKey) else { return }
        play(UserDefaults.standard.string(forKey: alert.blocked ? blockedKey : doneKey) ?? none)
    }
}
