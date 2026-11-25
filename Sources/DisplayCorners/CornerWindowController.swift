import AppKit
import CoreGraphics
import Foundation

extension NSScreen {
    /// The built-in panel, not merely the first screen in `screens`.
    static var builtIn: NSScreen? {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        guard count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        guard let id = ids.first(where: { CGDisplayIsBuiltin($0) != 0 }) else { return nil }
        return screens.first { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
    }
}

final class CornerWindowController {
    let debug: Bool

    private var window: NSWindow?
    private let overlay = CornerOverlayView()
    private let watcher = FullscreenWatcher()
    private var screenObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var radius: CGFloat = 0
    private var hiddenByFullscreen = false

    init(debug: Bool) {
        self.debug = debug
    }

    func start() {
        guard let screen = NSScreen.builtIn ?? NSScreen.main ?? NSScreen.screens.first else {
            Log.line("no display available")
            return
        }
        let win = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.isMovableByWindowBackground = false
        win.level = .screenSaver
        // A normal floating window rides its desktop during a space swipe.
        // `canJoinAllSpaces` keeps this window on every space; full-screen
        // spaces are handled explicitly in setHidden().
        win.collectionBehavior = [.canJoinAllSpaces, .stationary]
        win.sharingType = debug ? .readOnly : .none
        win.contentView = overlay
        self.window = win
        rebuild(screen: screen)

        watcher.onChange = { [weak self] full in
            self?.setHidden(full)
        }
        watcher.start()
        // The watcher's first refresh is asynchronous; hide synchronously if
        // we are launched inside a full-screen space so there is no flash.
        if watcher.isFullscreenNow { setHidden(true) }
        if !hiddenByFullscreen { win.orderFrontRegardless() }

        let screenName = NSApplication.didChangeScreenParametersNotification
        screenObserver = NotificationCenter.default.addObserver(
            forName: screenName, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self,
                  let screen = NSScreen.builtIn ?? NSScreen.main ?? NSScreen.screens.first else { return }
            self.window?.setFrame(screen.frame, display: false)
            self.rebuild(screen: screen)
            self.setHidden(self.watcher.isFullscreenNow)
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.setHidden(self.watcher.isFullscreenNow)
        }
        Log.line("window level=\(win.level.rawValue) sharing=\(win.sharingType.rawValue) debug=\(debug)")
    }

    private func rebuild(screen: NSScreen) {
        // Simple fixed radius — no eyeballing, no panel probing. Override with
        // DISPLAY_CORNERS_RADIUS; debug can force any radius for verification.
        let env = ProcessInfo.processInfo.environment
        let forced = debug ? Double(env["DISPLAY_CORNERS_FORCE_RADIUS"] ?? "") : nil
        let configured = Double(env["DISPLAY_CORNERS_RADIUS"] ?? "") ?? 14
        let value = forced ?? configured
        guard value.isFinite, value >= 1, value <= 64 else {
            Log.line("invalid radius \(value), keeping previous \(radius)")
            return
        }
        let r = rint(value)
        radius = r
        overlay.radius = r
        overlay.color = debug ? .systemPink : .black
        Log.line("shape source=fixed-radius radius=\(r) debug=\(debug)")
        window?.contentView?.needsDisplay = true
    }

    private func setHidden(_ hidden: Bool) {
        hiddenByFullscreen = hidden
        guard let window else { return }
        if hidden {
            if window.isVisible { window.orderOut(nil) }
        } else if !window.isVisible {
            window.orderFrontRegardless()
        }
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }
}
