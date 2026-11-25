import AppKit
import CoreGraphics
import Darwin
import Foundation

/// Event-driven full-screen detection. No polling, no timers: it only runs on
/// workspace notifications (app activation, space change, app launch/quit).
final class FullscreenWatcher {
    var onChange: ((Bool) -> Void)?

    private var tokens: [NSObjectProtocol] = []
    private var last: Bool?
    private var generation: UInt64 = 0
    private let queue = DispatchQueue(label: "corners.fullscreen", qos: .utility)

    private typealias GetSpaceFn = @convention(c) () -> UInt64
    private typealias SpaceTypeFn = @convention(c) (UInt64, UInt64) -> Int32

    private static let skyLight = dlopen(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW | RTLD_LOCAL
    )
    private static let getSpace: GetSpaceFn? = {
        guard let h = skyLight, let p = dlsym(h, "SLSGetActiveSpace") else { return nil }
        return unsafeBitCast(p, to: GetSpaceFn.self)
    }()
    private static let spaceType: SpaceTypeFn? = {
        guard let h = skyLight, let p = dlsym(h, "SLSSpaceGetType") else { return nil }
        return unsafeBitCast(p, to: SpaceTypeFn.self)
    }()

    /// Synchronous, main-thread-safe snapshot used at startup and after wake.
    var isFullscreenNow: Bool {
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return Self.isFullscreen(frontPID: frontPID, frame: NSScreen.main?.frame)
    }

    func start() {
        guard tokens.isEmpty else { return }
        let nc = NSWorkspace.shared.notificationCenter
        [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
            NSWorkspace.didWakeNotification
        ].forEach { name in
            tokens.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
        tokens.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil, queue: .main
            ) { [weak self] _ in self?.refresh() }
        )
        refresh()
    }

    private func refresh() {
        generation += 1
        let ticket = generation
        // didActivateApplicationNotification can be posted before
        // frontmostApplication is updated; read it one turn later on main.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.generation == ticket else { return }
            let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let frame = NSScreen.main?.frame
            self.queue.async {
                let value = Self.isFullscreen(frontPID: frontPID, frame: frame)
                Log.line("check frontmost=\(frontPID.map(String.init) ?? "none") fullscreen=\(value)")
                DispatchQueue.main.async {
                    guard self.generation == ticket else { return }
                    guard self.last != value else { return }
                    self.last = value
                    Log.line("fullscreen=\(value) frontmost=\(frontPID.map(String.init) ?? "none")")
                    self.onChange?(value)
                }
            }
        }
    }

    /// A frontmost app owning an on-screen window that covers the built-in
    /// display is, for our purposes, a full-screen app.
    private static func isFullscreen(frontPID: pid_t?, frame: CGRect?) -> Bool {
        // Private, optional: the WindowServer knows whether the active space
        // is a full-screen space. If Apple removes these symbols we fall back
        // to the public CGWindow heuristic below and keep working.
        if let getSpace, let spaceType {
            let type = spaceType(0, getSpace())
            Log.line("active space type=\(type)")
            if type == 1 || type == 2 { return true }
        }
        guard let frontPID,
              let frame,
              frontPID != ProcessInfo.processInfo.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return false }

        return list.contains { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid == frontPID,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return false }
            let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? -1
            let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.floatValue ?? 0
            // Convert CGWindow's top-left coordinates into AppKit's
            // bottom-left space before comparing with NSScreen.frame.
            let appKitRect = CGRect(
                x: rect.origin.x,
                y: frame.height - rect.origin.y - rect.height,
                width: rect.width,
                height: rect.height
            )
            let coverage = (appKitRect.width * appKitRect.height) / (frame.width * frame.height)
            return layer <= 0 && alpha > 0.5 && coverage >= 0.95 &&
                abs(appKitRect.origin.x - frame.origin.x) < 2 &&
                appKitRect.origin.y >= frame.origin.y - 2 &&
                appKitRect.origin.y <= frame.origin.y + 32
        }
    }

    func stop() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        tokens.forEach { token in
            NotificationCenter.default.removeObserver(token)
            workspaceCenter.removeObserver(token)
        }
        tokens.removeAll()
        onChange = nil
    }

    deinit { stop() }
}
