// Notification sounds: which one plays for each kind of alert, and the window that picks them.
import AppKit
import SwiftUI

enum Sounds {
    static let none = "None"
    static let blockedKey = "soundBlocked", doneKey = "soundDone", volumeKey = "soundVolume"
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

    static func play(blocked: Bool) {
        play(UserDefaults.standard.string(forKey: blocked ? blockedKey : doneKey) ?? none)
    }
}

struct SettingsView: View {
    @AppStorage(Sounds.blockedKey) private var blocked = "Submarine"
    @AppStorage(Sounds.doneKey) private var done = "Glass"
    @AppStorage(Sounds.volumeKey) private var volume = 0.7
    let preview: (_ blocked: Bool) -> Void

    var body: some View {
        Form {
            Section("Sounds") {
                row("Needs you", selection: $blocked, blocked: true)
                row("Finished", selection: $done, blocked: false)
                Slider(value: $volume, in: 0...1) {
                    Text("Volume")
                } minimumValueLabel: {
                    Image(systemName: "speaker.fill")
                } maximumValueLabel: {
                    Image(systemName: "speaker.wave.3.fill")
                } onEditingChanged: { editing in
                    if !editing { Sounds.play(done) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 200)
    }

    private func row(_ title: String, selection: Binding<String>, blocked: Bool) -> some View {
        HStack {
            Picker(title, selection: selection) {
                Text(Sounds.none).tag(Sounds.none)
                Divider()
                ForEach(Sounds.files, id: \.name) { Text($0.name).tag($0.name) }
            }
            .onChange(of: selection.wrappedValue) { _, name in Sounds.play(name) }
            Button("Preview") { preview(blocked) }
        }
    }
}
