import AppKit
import CoreGraphics
import Foundation

private struct DisplayOverlay {
    let window: NSWindow
    let view: CornerOverlayView
}

/// One pinned overlay per attached display. Each window uses
/// `canJoinAllSpaces` + `stationary`, so it stays put on every space and in
/// every application, while full-screen spaces hide only their own display.
final class CornerWindowController {
    let debug: Bool

    private var entries: [UInt32: DisplayOverlay] = [:]
    private let watcher = FullscreenWatcher()
    private var screenObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var radius: CGFloat = 0
    private var hiddenIDs: Set<UInt32> = []

    init(debug: Bool) { self.debug = debug }

    func start() {
        reconcile()
        watcher.onChange = { [weak self] ids in self?.setHidden(ids) }
        watcher.start()
        // No flash if launched inside a full-screen space.
        setHidden(watcher.isFullscreenNow)

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.reconcile()
            self.applyRadius()
            self.setHidden(self.watcher.isFullscreenNow)
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.reconcile()
            self.setHidden(self.watcher.isFullscreenNow)
        }
        Log.line("overlays=\\(entries.count) level=\\(entries.values.first?.window.level.rawValue ?? 0) sharing=\\(entries.values.first?.window.sharingType.rawValue ?? 0) debug=\\(debug)")
    }

    /// Creates/removes/updates one full-display window per attached screen.
    private func reconcile() {
        let screens = NSScreen.screens
        var seen: Set<UInt32> = []
        for screen in screens {
            guard let id = screen.displayID else { continue }
            seen.insert(id)
            if let entry = entries[id] {
                entry.window.setFrame(screen.frame, display: false)
                continue
            }
            let win = NSWindow(
                contentRect: screen.frame, styleMask: [.borderless],
                backing: .buffered, defer: false, screen: screen
            )
            win.isOpaque = false
            win.backgroundColor = .clear
            win.hasShadow = false
            win.ignoresMouseEvents = true
            win.isMovableByWindowBackground = false
            win.level = .screenSaver
            // Unlike a normal always-on-top window this one does not ride its
            // desktop during a space swipe; it stays pinned to the glass.
            win.collectionBehavior = [.canJoinAllSpaces, .stationary]
            win.sharingType = debug ? .readOnly : .none
            let view = CornerOverlayView()
            view.radius = radius
            view.color = debug ? .systemPink : .black
            win.contentView = view
            entries[id] = DisplayOverlay(window: win, view: view)
        }
        for (id, entry) in entries where !seen.contains(id) {
            entry.window.orderOut(nil)
            entry.window.close()
            entries.removeValue(forKey: id)
        }
        applyRadius()
    }

    /// Fixed radius for all displays; no system panel probing. Override with
    /// DISPLAY_CORNERS_RADIUS; debug can force any radius for verification.
    private func applyRadius() {
        let env = ProcessInfo.processInfo.environment
        let forced = debug ? Double(env["DISPLAY_CORNERS_FORCE_RADIUS"] ?? "") : nil
        let configured = Double(env["DISPLAY_CORNERS_RADIUS"] ?? "") ?? 14
        let value = forced ?? configured
        guard value.isFinite, value >= 1, value <= 64 else {
            Log.line("invalid radius \\(value), keeping previous \\(radius)")
            return
        }
        let r = rint(value)
        radius = r
        for entry in entries.values {
            entry.view.radius = r
            entry.view.color = debug ? .systemPink : .black
            entry.window.contentView?.needsDisplay = true
        }
        Log.line("shape source=fixed-radius radius=\\(r) displays=\\(entries.count) debug=\\(debug)")
    }

    private func setHidden(_ ids: Set<UInt32>) {
        hiddenIDs = ids
        for (id, entry) in entries {
            if ids.contains(id) {
                if entry.window.isVisible { entry.window.orderOut(nil) }
            } else if !entry.window.isVisible {
                entry.window.orderFrontRegardless()
            }
        }
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }
}
