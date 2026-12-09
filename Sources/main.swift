// HerdrNotch: shows Herdr agent alerts as a panel that grows out of the Mac notch.
//   open -g -n HerdrNotch.app --args post <blocked|done> <agent> <space> <tab> <message> <terminal> [stamp]
//   open -g -n HerdrNotch.app --args clear <terminal> [stamp]
// One resident instance owns the panel; later launches hand it their message and exit.
import AppKit
import OSLog
import SwiftUI

// For finding out why a panel stopped showing. Alert text is never logged.
let log = Logger(subsystem: "dev.ircham.herdr-notch", category: "panel")

extension Alert {
    var status: String { blocked ? "Needs you" : "Finished" }
    var tint: Color { Color(nsColor: blocked ? .systemOrange : .systemGreen) }
    // The space names the notification; without one the agent has to.
    var title: String { space.isEmpty ? agent : space }
}

// Hidden is the bare notch. Opening is one movement: no in-between stop.
enum Stage { case hidden, expanded }

enum Motion {
    static let hover = Animation.spring(response: 0.32, dampingFraction: 0.86)

    // Keyframes of one number, 0 (the bare notch) to 1 (open). Width, height, corners and content all
    // read it, so they cannot drift apart. Starting from the current value keeps it interruptible.
    static func open(from value: Double) -> KeyframeTimeline<Double> {
        KeyframeTimeline(initialValue: value) {
            KeyframeTrack(\Double.self) {
                // Ease out of the notch, run a hair past, then ease back to rest.
                LinearKeyframe(1.018, duration: 0.44, timingCurve: curve(0.30, 0.55, 0.15, 1.0))
                LinearKeyframe(1.0, duration: 0.22, timingCurve: curve(0.45, 0.0, 0.55, 1.0))
            }
        }
    }

    static func close(from value: Double) -> KeyframeTimeline<Double> {
        KeyframeTimeline(initialValue: value) {
            KeyframeTrack(\Double.self) {
                LinearKeyframe(0.0, duration: 0.40, timingCurve: curve(0.55, 0.0, 0.15, 1.0))
            }
        }
    }

    private static func curve(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> UnitCurve {
        .bezier(startControlPoint: UnitPoint(x: x1, y: y1), endControlPoint: UnitPoint(x: x2, y: y2))
    }
}

// Plays a timeline in step with the display's refresh.
final class Player: NSObject {
    private var link: CADisplayLink?
    private var timeline: KeyframeTimeline<Double>?
    private var began: CFTimeInterval?
    private var update: (Double) -> Void = { _ in }
    private var done: () -> Void = {}
    weak var view: NSView?

    func play(_ timeline: KeyframeTimeline<Double>, update: @escaping (Double) -> Void, done: @escaping () -> Void) {
        stop()
        (self.timeline, self.update, self.done) = (timeline, update, done)
        guard let view else {
            update(timeline.value(time: timeline.duration))
            done()
            return
        }
        link = view.displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        (link, began) = (nil, nil)
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let timeline else { return }
        let start = began ?? link.timestamp
        began = start
        let time = link.targetTimestamp - start
        update(timeline.value(time: min(time, timeline.duration)))
        if time >= timeline.duration {
            stop()
            done()
        }
    }
}

final class Model: ObservableObject {
    @Published var current: Alert?
    @Published var stage = Stage.hidden
    @Published var progress = 0.0
    let player = Player()
    @Published var waiting = 0
    var notch = CGSize(width: 185, height: 32)

    private var queue = AlertQueue()
    private var timer: Timer?
    // Bumped on every show and close so that steps still pending from before are ignored.
    private var turn = 0
    private var closing = false
    // The pointer is on the panel.
    private var held = false
    // One that was set aside for a more urgent one does not sound again.
    private var sounded: Set<UUID> = []
    var onShow: () -> Void = {}
    var onIdle: () -> Void = {}
    var onSound: (Alert) -> Void = { _ in }
    var onSettings: () -> Void = {}

    var state: String {
        "current=\(current?.terminal ?? "-") stage=\(stage) progress=\(String(format: "%.2f", progress)) "
            + "waiting=\(waiting) closing=\(closing) held=\(held)"
    }

    func push(_ alert: Alert, stamp: Double = 0) {
        queue.push(alert, stamp: stamp, held: held)
        sync()
    }

    func clear(_ terminal: String, stamp: Double) {
        queue.clear(terminal, stamp: stamp, held: held)
        sync()
    }

    // Shows the next waiting alert, or goes back into the notch.
    func dismiss() {
        queue.advance()
        sync()
    }

    // Brings the panel in line with the queue.
    private func sync() {
        withAnimation(Motion.hover) { waiting = queue.waiting.count }
        if let next = queue.current {
            if next.id != current?.id || closing { show(next) }
        } else if current != nil && !closing {
            close()
        }
    }

    private func show(_ alert: Alert) {
        closing = false
        // The window is placed before anything animates, or its own resize is animated too.
        onShow()
        turn += 1
        // While already open the next alert cross-fades in place instead of closing first.
        if stage == .hidden {
            // A close still running would otherwise finish and take this alert away with it.
            player.stop()
            current = alert
            // One frame as the bare notch first, so the opening starts exactly there.
            after(0.03) { self.reveal() }
        } else {
            withAnimation(Motion.hover) { current = alert }
        }
        timer?.invalidate()
        if !held { schedule(Preferences.seconds(alert)) }
        if sounded.insert(alert.id).inserted { onSound(alert) }
    }

    private func after(_ seconds: Double, _ step: @escaping () -> Void) {
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { if mine == self.turn { step() } }
    }

    private func schedule(_ seconds: Double) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in self?.dismiss() }
    }

    func hover(_ inside: Bool) {
        held = inside
        log.notice("hover \(inside): \(self.state, privacy: .public)")
        guard stage != .hidden else { return }
        if inside {
            timer?.invalidate()
            return
        }
        queue.promote(held: false)
        if queue.current?.id == current?.id { schedule(3) } else { sync() }
    }

    // Goes back into the notch the way it came out.
    private func close() {
        timer?.invalidate()
        turn += 1
        closing = true
        held = false
        stage = .hidden
        log.notice("close began: \(self.state, privacy: .public)")
        player.play(Motion.close(from: progress), update: { [unowned self] in progress = $0 }) { [unowned self] in
            closing = false
            current = nil
            sounded = []
            log.notice("close ended: \(self.state, privacy: .public)")
            onIdle()
        }
    }

    private func reveal() {
        stage = .expanded
        player.play(Motion.open(from: progress), update: { [unowned self] in progress = $0 }, done: {})
    }

    // Jumps to the agent. The program path is fixed and arguments are not run through a shell.
    func activate() {
        guard let alert = current else { return }
        defer { dismiss() }
        guard !alert.preview else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser
        if let data = try? JSONSerialization.data(withJSONObject: ["terminal": alert.terminal]),
           let json = String(data: data, encoding: .utf8) {
            let process = Process()
            process.executableURL = home.appendingPathComponent(".local/bin/herdr-app")
            process.arguments = ["do", "agent.focus", json]
            process.terminationHandler = {
                if $0.terminationStatus != 0 { NSLog("HerdrNotch: agent.focus exited with %d", $0.terminationStatus) }
            }
            do { try process.run() } catch { NSLog("HerdrNotch: couldn't run herdr-app: %@", error.localizedDescription) }
        }
        let app = home.appendingPathComponent("Applications/Herdr.app")
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { NSLog("HerdrNotch: couldn't open Herdr: %@", error.localizedDescription) }
        }
    }
}

// The notch silhouette: concave shoulders at the bezel, continuous-curvature corners below.
// It draws itself from the top centre of a fixed frame, so it can only grow evenly out of the notch.
struct NotchShape: Shape {
    var width: CGFloat
    var height: CGFloat
    var top: CGFloat
    var bottom: CGFloat
    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(width, height), AnimatablePair(top, bottom)) }
        set {
            (width, height) = (newValue.first.first, newValue.first.second)
            (top, bottom) = (newValue.second.first, newValue.second.second)
        }
    }

    func path(in frame: CGRect) -> Path {
        let r = CGRect(x: frame.midX - width / 2, y: frame.minY, width: width, height: height)
        let left = r.minX + top, right = r.maxX - top
        // A longer, eased curve reads like hardware; a circular arc shows where it starts.
        let b = min(bottom * 1.28, (r.height - top), (right - left) / 2)
        let k = b * 0.64
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addCurve(to: CGPoint(x: left, y: r.minY + top),
                   control1: CGPoint(x: r.minX + top * 0.6, y: r.minY), control2: CGPoint(x: left, y: r.minY + top * 0.4))
        p.addLine(to: CGPoint(x: left, y: r.maxY - b))
        p.addCurve(to: CGPoint(x: left + b, y: r.maxY),
                   control1: CGPoint(x: left, y: r.maxY - b + k), control2: CGPoint(x: left + b - k, y: r.maxY))
        p.addLine(to: CGPoint(x: right - b, y: r.maxY))
        p.addCurve(to: CGPoint(x: right, y: r.maxY - b),
                   control1: CGPoint(x: right - b + k, y: r.maxY), control2: CGPoint(x: right, y: r.maxY - b + k))
        p.addLine(to: CGPoint(x: right, y: r.minY + top))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY),
                   control1: CGPoint(x: right, y: r.minY + top * 0.4), control2: CGPoint(x: r.maxX - top * 0.6, y: r.minY))
        p.closeSubpath()
        return p
    }
}

// The agent's own mark, taken from herdr-app's icon set.
struct AgentIcon: View {
    let alert: Alert

    private static let marks: [(match: String, file: String, template: Bool)] = [
        ("claude", "claude", false), ("codex", "codex", false), ("antigravity", "antigravity", false),
        ("gemini", "gemini", true), ("copilot", "copilot", true), ("cursor", "cursor", true),
    ]

    private var image: (NSImage, Bool)? {
        let name = alert.agent.lowercased()
        guard let mark = Self.marks.first(where: { name.contains($0.match) }) else { return nil }
        let path = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/herdr-app/icons/\(mark.file).svg").path
        // The files size themselves "1em", which rasterizes as a few pixels; give them real ones.
        guard let svg = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        let sized = svg.replacingOccurrences(of: "\"1em\"", with: "\"96\"")
        return NSImage(data: Data(sized.utf8)).map { ($0, mark.template) }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.13), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 0.5)
            if let (picture, template) = image {
                Image(nsImage: picture).renderingMode(template ? .template : .original)
                    .resizable().interpolation(.high).scaledToFit()
                    .foregroundStyle(.white).frame(width: 23, height: 23)
            } else {
                Image(systemName: "terminal.fill").font(.system(size: 16)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(width: 38, height: 38)
    }
}

struct Check: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.28, y: r.minY + r.height * 0.53))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.44, y: r.minY + r.height * 0.68))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.73, y: r.minY + r.height * 0.35))
        return p
    }
}

// A tick that draws itself when finished; a ring that keeps calling while it waits for you.
struct StatusGlyph: View {
    let alert: Alert
    let shown: Bool
    let still: Bool

    var body: some View {
        ZStack {
            if alert.blocked {
                if shown && !still {
                    Circle().stroke(alert.tint, lineWidth: 1.5)
                        .phaseAnimator([false, true]) { ring, out in
                            ring.scaleEffect(out ? 1.6 : 1).opacity(out ? 0 : 0.7)
                        } animation: { out in out ? .easeOut(duration: 1.3) : .linear(duration: 0.01) }
                }
                Circle().fill(alert.tint.opacity(0.22))
                Image(systemName: "exclamationmark").font(.system(size: 9.5, weight: .heavy)).foregroundStyle(alert.tint)
            } else {
                Circle().fill(alert.tint.opacity(0.22))
                Check().trim(from: 0, to: shown ? 1 : 0)
                    .stroke(alert.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .animation(.easeOut(duration: 0.32).delay(0.22), value: shown)
            }
        }
        .frame(width: 18, height: 18)
    }
}

struct NotchView: View {
    @ObservedObject var model: Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var pressed = false
    @AppStorage(Sounds.mutedKey) private var muted = false

    static let width: CGFloat = 390
    static let maxBody: CGFloat = 92
    private static let textLeading: CGFloat = 84
    private static let textTrailing: CGFloat = 28

    // As tall as the message needs: none, one line or two.
    private var bodyHeight: CGFloat {
        guard let message = model.current?.message, !message.isEmpty else { return 62 }
        let oneLine = (message as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width
        return oneLine <= Self.width - Self.textLeading - Self.textTrailing ? 76 : Self.maxBody
    }

    var body: some View {
        let notch = model.notch
        let expanded = model.stage == .expanded
        // Reduced motion keeps the full shape and only fades.
        let p = reduceMotion ? 1 : model.progress
        let fade = min(max((model.progress - 0.30) / 0.60, 0), 1)
        func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * p }
        // At zero this is the hardware notch exactly: its width, its height, no shoulders.
        let shape = NotchShape(width: mix(notch.width, Self.width), height: mix(notch.height, notch.height + bodyHeight),
                               top: mix(0, 12), bottom: mix(9, 28))

        // Everything inside is laid out at its final place and grows with the surface as one piece.
        let canvas = ZStack(alignment: .topLeading) {
            Color.clear
            if let alert = model.current {
                header(alert)
                details(alert)
                AgentIcon(alert: alert)
                    .position(x: 50, y: notch.height + bodyHeight / 2 - 5)
                    .id(alert.id)
                    .transition(.opacity)
                StatusGlyph(alert: alert, shown: expanded, still: reduceMotion)
                    .position(x: Self.width - 37, y: notch.height / 2)
                    .id(alert.id)
            }
        }
        .frame(width: Self.width, height: notch.height + bodyHeight, alignment: .topLeading)
        .scaleEffect(mix(0.55, 1), anchor: .top)
        .blur(radius: reduceMotion ? 0 : 8 * (1 - fade))
        .opacity(fade)

        return ZStack(alignment: .topLeading) {
            shape.fill(.black)
            canvas
            // Barely there, and only low down, so the surface still reads as part of the hardware.
            shape.stroke(LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .white.opacity(hovering ? 0.16 : 0.07), location: 1)],
                                        startPoint: .top, endPoint: .bottom), lineWidth: 1)
                .opacity(fade)
        }
        .frame(width: Self.width, height: notch.height + Self.maxBody, alignment: .topLeading)
        .clipShape(shape)
        .contentShape(shape)
        .shadow(color: .black.opacity(fade * (hovering ? 0.52 : 0.38)), radius: hovering ? 24 : 18, y: hovering ? 11 : 8)
        .opacity(reduceMotion ? fade : 1)
        .scaleEffect(pressed ? 0.975 : (hovering && expanded && !reduceMotion ? 1.016 : 1), anchor: .top)
        .animation(Motion.hover, value: hovering)
        .animation(Motion.hover, value: pressed)
        .onHover { inside in
            hovering = inside
            model.hover(inside)
        }
        // Feedback on press, commit on release; a flick upwards puts it away.
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in pressed = true }
            .onEnded { drag in
                pressed = false
                if drag.predictedEndTranslation.height < -30 { model.dismiss() }
                else if abs(drag.translation.width) < 12 && abs(drag.translation.height) < 12 { model.activate() }
            })
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contextMenu {
            Toggle("Mute Sounds", isOn: $muted)
            Button("Settings…") { model.onSettings() }
        }
        // A window that went away never reports the pointer leaving.
        .onChange(of: model.stage) { _, stage in
            if stage == .hidden { (hovering, pressed) = (false, false) }
        }
        .environment(\.colorScheme, .dark)
    }

    // Beside the notch while expanded: who is notifying, and how many more are waiting.
    private func header(_ alert: Alert) -> some View {
        HStack(spacing: 6) {
            Text(hovering ? "Open ↗" : "Herdr").contentTransition(.opacity)
                .foregroundStyle(.white.opacity(hovering ? 0.85 : 0.38))
            Spacer()
            if model.waiting > 0 {
                Text("+\(model.waiting)").contentTransition(.numericText()).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 6).padding(.vertical, 1.5)
                    .background(Capsule().fill(.white.opacity(0.13)))
                    .padding(.trailing, 24)
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .padding(.leading, 30).padding(.trailing, 30)
        .frame(width: Self.width, height: model.notch.height)
    }

    private func details(_ alert: Alert) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(alert.title).font(.system(size: 14.5, weight: .semibold)).tracking(-0.15).foregroundStyle(.white)
            HStack(spacing: 5) {
                if !alert.space.isEmpty {
                    Text(alert.agent).foregroundStyle(.white.opacity(0.78))
                    Text("·").foregroundStyle(.white.opacity(0.30))
                }
                Text(alert.status).foregroundStyle(alert.tint)
                if !alert.tab.isEmpty {
                    Text("·  \(alert.tab)").foregroundStyle(.white.opacity(0.36))
                }
            }
            .font(.system(size: 12, weight: .medium))
            if !alert.message.isEmpty {
                Text(alert.message).font(.system(size: 12)).foregroundStyle(.white.opacity(0.52))
                    .lineLimit(2).padding(.top, 2)
            }
        }
        .lineLimit(1)
        .frame(width: Self.width - Self.textLeading - Self.textTrailing, height: bodyHeight - 10, alignment: .leading)
        .offset(x: Self.textLeading, y: model.notch.height)
        .id(alert.id)
        .transition(.opacity)
    }
}

// Takes the first click even though the app is never active.
final class ClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    var panel: NSPanel!
    private let first: Message
    private let server: Int32
    private var incoming: DispatchSourceRead?
    private var settings: NSWindow?

    init(first: Message, server: Int32) { (self.first, self.server) = (first, server) }

    // Opening the app again (Finder, Spotlight) while it is running shows the settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func showSettings() {
        if settings == nil {
            let view = SettingsView { [unowned self] blocked in
                model.push(Alert(kind: blocked ? "blocked" : "done", agent: "Claude Code", space: "Preview", tab: "",
                                 message: blocked ? "This is how a question looks and sounds." : "This is how a finished task looks and sounds.",
                                 terminal: "preview"))
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable]
            window.title = "Herdr Notch"
            window.isReleasedWhenClosed = false
            window.center()
            settings = window
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.contentView = ClickHostingView(rootView: NotchView(model: model))
        model.player.view = panel.contentView
        model.onShow = { [unowned self] in place() }
        model.onIdle = { [unowned self] in panel.orderOut(nil) }
        model.onSound = { Sounds.play(for: $0) }
        model.onSettings = { [unowned self] in showSettings() }
        handle(first)
        // Read only now that the panel exists; anything sent earlier is waiting on the socket.
        let source = DispatchSource.makeReadSource(fileDescriptor: server, queue: .main)
        source.setEventHandler { [unowned self] in
            if let message = IPC.receive(server) { handle(message) }
        }
        source.resume()
        incoming = source
    }

    private func handle(_ message: Message) {
        switch message.command {
        // A kind that is turned off still replaces what its terminal said before.
        case .post(let alert) where !Preferences.shows(alert): model.clear(alert.terminal, stamp: message.stamp)
        case .post(let alert): model.push(alert, stamp: message.stamp)
        case .clear(let terminal): model.clear(terminal, stamp: message.stamp)
        case .settings: showSettings()
        }
        let received = switch message.command {
        case .post(let alert): "post \(alert.kind) \(alert.terminal)"
        case .clear(let terminal): "clear \(terminal)"
        case .settings: "settings"
        }
        log.notice("\(received, privacy: .public): \(self.model.state, privacy: .public) visible=\(self.panel.isVisible)")
    }

    // The notched display if there is one, else the main display with a slim stand-in notch.
    private func place() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else {
            log.error("no screen to place the panel on")
            return
        }
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            model.notch = CGSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
        } else {
            model.notch = CGSize(width: 180, height: 30)
        }
        let size = CGSize(width: NotchView.width + 60, height: model.notch.height + NotchView.maxBody + 44)
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        log.notice("placed at \(NSStringFromRect(self.panel.frame), privacy: .public) visible=\(self.panel.isVisible)")
    }
}

// With no arguments, or "settings", it opens the settings instead of posting an alert.
UserDefaults.standard.register(defaults: Sounds.defaults.merging(Preferences.defaults) { first, _ in first })
func fail(_ text: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(code)
}
guard let message = Message(arguments: Array(CommandLine.arguments.dropFirst())) else {
    fail("usage: HerdrNotch [settings | post <blocked|done> <agent> <space> <tab> <message> <terminal> [stamp] | clear <terminal> [stamp]]", code: 64)
}

// The lock decides who owns the panel; it is released when that process exits. The holder may not
// be listening yet, or may be about to exit, so a failed hand-over tries both again for a while.
let lock = open(NSTemporaryDirectory() + "herdr-notch.lock", O_CREAT | O_RDWR, 0o600)
var attempts = 0
while flock(lock, LOCK_EX | LOCK_NB) != 0 {
    if IPC.send(message) { exit(0) }
    attempts += 1
    if attempts == 40 { fail("HerdrNotch: the running instance is not answering", code: 1) }
    usleep(50_000)
}
// Nothing is showing, so there is nothing to clear.
if case .clear = message.command { exit(0) }
guard let server = IPC.listen() else { fail("HerdrNotch: couldn't listen on \(IPC.path)", code: 1) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate(first: message, server: server)
app.delegate = delegate
app.run()
