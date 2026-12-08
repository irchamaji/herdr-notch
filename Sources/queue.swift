// What is on show and what waits. No UI here, so tests/queue_tests.swift runs it as it is.
import Foundation

struct Alert: Codable, Equatable, Identifiable {
    var id = UUID()
    let kind, agent, space, tab, message, terminal: String

    var blocked: Bool { kind == "blocked" }
    // Sent by the settings window; there is no agent behind it.
    var preview: Bool { terminal == "preview" }
}

// What one launch of the app asks for. `stamp` is when the agent's status changed (ms), or 0.
struct Message: Codable, Equatable {
    enum Command: Codable, Equatable {
        case post(Alert)
        case clear(String)
        case settings
    }
    let command: Command
    var stamp: Double = 0

    init(command: Command, stamp: Double = 0) {
        (self.command, self.stamp) = (command, stamp)
    }

    init?(arguments a: [String]) {
        switch a.first {
        case nil:
            self.init(command: .settings)
        case "settings" where a.count == 1:
            self.init(command: .settings)
        case "post" where a.count == 7 || a.count == 8:
            let alert = Alert(kind: a[1], agent: a[2], space: a[3], tab: a[4], message: a[5], terminal: a[6])
            self.init(command: .post(alert), stamp: a.count == 8 ? Double(a[7]) ?? 0 : 0)
        case "clear" where a.count == 2 || a.count == 3:
            self.init(command: .clear(a[1]), stamp: a.count == 3 ? Double(a[2]) ?? 0 : 0)
        default:
            return nil
        }
    }
}

// Needs-you goes before finished; within each, first come first shown. One alert per terminal.
// `held` is true while the pointer is on the panel: what is under it is never swapped for another.
struct AlertQueue {
    private(set) var current: Alert?
    private(set) var waiting: [Alert] = []
    private var latest: [String: Double] = [:]

    mutating func push(_ alert: Alert, stamp: Double = 0, held: Bool = false) {
        guard accept(alert.terminal, stamp) else { return }
        waiting.removeAll { $0.terminal == alert.terminal }
        if current == nil || current?.terminal == alert.terminal { current = alert } else { insert(alert) }
        promote(held: held)
    }

    // The agent moved on, so what it said no longer applies.
    mutating func clear(_ terminal: String, stamp: Double = 0, held: Bool = false) {
        guard accept(terminal, stamp) else { return }
        waiting.removeAll { $0.terminal == terminal }
        if current?.terminal == terminal && !held { advance() }
    }

    mutating func advance() {
        current = waiting.isEmpty ? nil : waiting.removeFirst()
    }

    // A waiting needs-you takes the place of a shown finished, which goes back to wait.
    mutating func promote(held: Bool) {
        guard !held, let shown = current, !shown.blocked, waiting.first?.blocked == true else { return }
        current = waiting.removeFirst()
        insert(shown, first: true)
    }

    private mutating func insert(_ alert: Alert, first: Bool = false) {
        let finished = waiting.firstIndex { !$0.blocked } ?? waiting.count
        let index = alert.blocked ? (first ? 0 : finished) : (first ? finished : waiting.count)
        waiting.insert(alert, at: index)
    }

    // Each message is its own process, so an older one can arrive after a newer one.
    private mutating func accept(_ terminal: String, _ stamp: Double) -> Bool {
        guard stamp > 0 else { return true }
        guard stamp >= latest[terminal, default: 0] else { return false }
        latest[terminal] = stamp
        return true
    }
}
