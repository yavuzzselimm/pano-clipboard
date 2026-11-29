import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A panel that can take keyboard focus without activating our app, so the
/// app the user was working in stays frontmost (like Spotlight).
final class HistoryPanel: NSPanel {
    var onClose: (() -> Void)?

    init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                   backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }
    }

    override var canBecomeKey: Bool { true }

    // Clicking anywhere else closes the panel.
    override func resignKey() {
        super.resignKey()
        close()
    }

    // Escape closes the panel.
    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func close() {
        super.close()
        onClose?()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let panelSize = NSSize(width: 340, height: 440)

    private let store = ClipboardStore()
    private let panel = HistoryPanel(size: AppDelegate.panelSize)
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "list.clipboard",
                                   accessibilityDescription: "Pano")
            button.target = self
            button.action = #selector(togglePanel)
        }

        // Drop the SwiftUI view when hidden so the next open starts fresh.
        // Deferred: close can be triggered from inside that view's own click handler.
        panel.onClose = { [weak panel] in
            DispatchQueue.main.async {
                guard let panel, !panel.isVisible else { return }
                panel.contentView = nil
            }
        }

        store.start()

        hotKey = HotKey(keyCode: kVK_ANSI_V, modifiers: cmdKey | controlKey) { [weak self] in
            MainActor.assumeIsolated { self?.togglePanel() }
        }
    }

    @objc func togglePanel() {
        if panel.isVisible {
            panel.close()
            return
        }

        let background = NSVisualEffectView()
        background.material = .popover
        background.state = .active
        let hosting = NSHostingView(rootView: HistoryView(
            store: store,
            onPick: { [weak self] item in self?.pick(item) },
            onQuit: { NSApp.terminate(nil) }
        ))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: background.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
        panel.contentView = background
        panel.setFrame(panelFrame(), display: false)
        panel.makeKeyAndOrderFront(nil)
    }

    /// Just below the menu bar icon, kept inside the screen.
    private func panelFrame() -> NSRect {
        let size = Self.panelSize
        guard let buttonFrame = statusItem.button?.window?.frame,
              let screen = statusItem.button?.window?.screen ?? NSScreen.main else {
            return NSRect(origin: .zero, size: size)
        }
        let visible = screen.visibleFrame
        var x = buttonFrame.midX - size.width / 2
        x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
        let y = buttonFrame.minY - size.height - 4
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func pick(_ item: ClipItem) {
        store.copyToPasteboard(item)
        panel.close()
    }
}
