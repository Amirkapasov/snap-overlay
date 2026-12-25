import AppKit

struct ModifierTap {
    private var since: Double?
    private var others: UInt32?
    private var lastOther = -Double.infinity
    private var blocked = false
    private var fireAt: Double?
    static let maxHold = 0.4
    static let quiet = 0.15

    mutating func step(active: Bool, otherModifiers: Bool, others now: UInt32, time: Double) -> Bool {
        if let old = others, old != now { lastOther = time }
        others = now
        if otherModifiers { lastOther = time }
        if lastOther == time { blocked = true; fireAt = nil }
        if active {
            if since == nil {
                since = time
                blocked = time - lastOther < Self.quiet
            }
        } else if let start = since {
            since = nil
            if !blocked && time - start <= Self.maxHold { fireAt = time + Self.quiet }
        }
        guard let at = fireAt, time >= at else { return false }
        fireAt = nil
        return true
    }
}

final class ControlWatcher {
    private var captureTap = ModifierTap()
    private var toggleTap = ModifierTap()
    private var timer: Timer?

    init(onTap: @escaping () -> Void, onToggleOverlay: @escaping () -> Void) {
        let t = Timer(timeInterval: 0.025, repeats: true) { [weak self] _ in
            guard let self else { return }
            let flags = CGEventSource.flagsState(.combinedSessionState)
            let cmd = flags.contains(.maskCommand)
            let opt = flags.contains(.maskAlternate)
            let ctrl = flags.contains(.maskControl)
            let shift = flags.contains(.maskShift)
            let fn = flags.contains(.maskSecondaryFn)

            let kinds: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
            var count: UInt32 = 0
            for k in kinds {
                count = count &+ CGEventSource.counterForEventType(.hidSystemState, eventType: k)
                    &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: k)
            }

            let now = ProcessInfo.processInfo.systemUptime
            let extraForCtrl: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskSecondaryFn]
            let extraForCmd: CGEventFlags = [.maskControl, .maskShift, .maskAlternate, .maskSecondaryFn]

            if self.captureTap.step(
                active: ctrl,
                otherModifiers: !flags.isDisjoint(with: extraForCtrl) || fn,
                others: count,
                time: now
            ) {
                onTap()
            }

            if self.toggleTap.step(
                active: cmd,
                otherModifiers: !flags.isDisjoint(with: extraForCmd) || fn,
                others: count,
                time: now
            ) {
                onToggleOverlay()
            }
        }
        RunLoop.main.add(t, forMode: .default)
        timer = t
    }
}

enum FullScreen {
    static func capture(done: @escaping ([Data]) -> Void) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("snap-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let files = NSScreen.screens.indices.map { dir.appendingPathComponent("\($0).png") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x"] + files.map(\.path)
        p.terminationHandler = { _ in
            let shots = files.compactMap { try? Data(contentsOf: $0) }
            try? FileManager.default.removeItem(at: dir)
            DispatchQueue.main.async { done(shots) }
        }
        do { try p.run() } catch { done([]) }
    }
}
