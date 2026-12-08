// What you can change: which alerts show, for how long, and how they sound.
import SwiftUI

enum Preferences {
    static let showBlockedKey = "showBlocked", showDoneKey = "showDone"
    static let secondsBlockedKey = "secondsBlocked", secondsDoneKey = "secondsDone"
    static let defaults: [String: Any] = [showBlockedKey: true, showDoneKey: true, secondsBlockedKey: 12, secondsDoneKey: 6]

    static func shows(_ alert: Alert) -> Bool {
        UserDefaults.standard.bool(forKey: alert.blocked ? showBlockedKey : showDoneKey)
    }

    static func seconds(_ alert: Alert) -> Double {
        UserDefaults.standard.double(forKey: alert.blocked ? secondsBlockedKey : secondsDoneKey)
    }
}

struct SettingsView: View {
    @AppStorage(Preferences.showBlockedKey) private var showBlocked = true
    @AppStorage(Preferences.showDoneKey) private var showDone = true
    @AppStorage(Preferences.secondsBlockedKey) private var secondsBlocked = 12
    @AppStorage(Preferences.secondsDoneKey) private var secondsDone = 6
    @AppStorage(Sounds.blockedKey) private var blocked = "Submarine"
    @AppStorage(Sounds.doneKey) private var done = "Glass"
    @AppStorage(Sounds.volumeKey) private var volume = 0.7
    @AppStorage(Sounds.mutedKey) private var muted = false
    let preview: (_ blocked: Bool) -> Void

    var body: some View {
        Form {
            section("Needs you", show: $showBlocked, seconds: $secondsBlocked, sound: $blocked, blocked: true)
            section("Finished", show: $showDone, seconds: $secondsDone, sound: $done, blocked: false)
            Section("Volume") {
                Toggle("Mute alerts", isOn: $muted)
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
        .frame(width: 420, height: 620)
    }

    private func section(_ title: String, show: Binding<Bool>, seconds: Binding<Int>, sound: Binding<String>,
                         blocked: Bool) -> some View {
        Section(title) {
            Toggle("Show at the notch", isOn: show)
            Group {
                Picker("Stays for", selection: seconds) {
                    ForEach([3, 6, 12, 20, 30, 60], id: \.self) { Text("\($0) seconds").tag($0) }
                }
                Picker("Sound", selection: sound) {
                    Text(Sounds.none).tag(Sounds.none)
                    Divider()
                    ForEach(Sounds.files, id: \.name) { Text($0.name).tag($0.name) }
                }
                .onChange(of: sound.wrappedValue) { _, name in Sounds.play(name) }
                Button("Preview") { preview(blocked) }
            }
            .disabled(!show.wrappedValue)
        }
    }
}
