import AppKit
import SwiftUI

@MainActor
final class StatusBarController {
    private let statusItem: NSStatusItem
    private let monitor: ClipboardMonitor
    private let popover: NSPopover
    private var clickMonitor: Any?
    private var hotkeyManager: HotkeyManager?

    init(monitor: ClipboardMonitor) {
        self.monitor = monitor
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true

        let view = HistoryView(
            monitor: monitor,
            onClear: { [weak monitor] in monitor?.clearHistory() },
            onQuit: { NSApplication.shared.terminate(nil) }
        )
        let host = NSHostingController(rootView: view)
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host

        // Global ⌘⇧K shortcut — no Accessibility permission needed via Carbon API
        let hk = HotkeyManager()
        hk.onActivate = { [weak self] in self?.togglePopover() }
        hk.register()
        hotkeyManager = hk

        if let button = statusItem.button {
            button.image = Self.makeMenuBarIcon()
            button.toolTip = "Klippy — Clipboard History"
            button.action = #selector(togglePopover)
            button.target = self
        }
    }

    /// Custom menu-bar mark: a stylized "K" inside a rounded square — drawn as a
    /// template image so macOS auto-tints it for light/dark menu bars and the
    /// active/highlighted states.
    private static func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            // Filled rounded-square badge
            let badge = NSBezierPath(
                roundedRect: NSRect(x: 1, y: 1, width: 16, height: 16),
                xRadius: 4.2, yRadius: 4.2
            )
            NSColor.black.setFill()
            badge.fill()

            // Knock out a heavy "K" glyph using destinationOut compositing —
            // produces a transparent K against the filled badge.
            let para = NSMutableParagraphStyle()
            para.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13, weight: .black),
                .foregroundColor: NSColor.black,
                .paragraphStyle: para
            ]
            let glyph = NSAttributedString(string: "K", attributes: attrs)

            if let ctx = NSGraphicsContext.current {
                ctx.saveGraphicsState()
                ctx.compositingOperation = .destinationOut
                glyph.draw(in: NSRect(x: 0, y: -0.5, width: 18, height: 18))
                ctx.restoreGraphicsState()
            }

            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()

        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.closePopover() }
        }
    }

    private func closePopover() {
        popover.performClose(nil)
        if let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
            clickMonitor = nil
        }
    }
}
