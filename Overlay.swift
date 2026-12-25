import AppKit

final class SingleAnswerPanel: NSPanel {
    private let label = NSTextField(labelWithString: "—")

    init() {
        super.init(
            contentRect: NSRect(x: 90, y: 90, width: 80, height: 38),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        level = .floating
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 80, height: 38))
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.clear.cgColor
        contentView = root

        label.alignment = .center
        label.font = .monospacedSystemFont(ofSize: 15, weight: .bold)
        label.textColor = NSColor.white.withAlphaComponent(0.5)
        label.translatesAutoresizingMaskIntoConstraints = false

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 2
        label.shadow = shadow

        root.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: root.leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -4)
        ])
    }

    func setAnswer(_ text: String) {
        label.stringValue = text.isEmpty ? "—" : text
        if !isVisible {
            orderFrontRegardless()
        }
    }

    func toggle() {
        if isVisible {
            orderOut(nil)
        } else {
            orderFrontRegardless()
        }
    }
}
