import AppKit
import CoreGraphics
import Darwin
import Foundation

/// Event-driven full-screen detection for every attached display. No polling,
/// no timers: it only runs on workspace notifications.
final class FullscreenWatcher {
    /// Display IDs that currently host a full-screen app.
    var onChange: ((Set<UInt32>) -> Void)?

    private var tokens: [NSObjectProtocol] = []
    private var last: Set<UInt32> = []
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
    var isFullscreenNow: Set<UInt32> {
        Self.isFullscreen(
            frontPID: NSWorkspace.shared.frontmostApplication?.processIdentifier,
            screens: NSScreen.screens.map { ($0.displayID ?? 0, $0.frame) }
        )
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
        // Activation notifications can precede frontmostApplication updates.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.generation == ticket else { return }
            let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let screens = NSScreen.screens.map { ($0.displayID ?? 0, $0.frame) }
            self.queue.async {
                let value = Self.isFullscreen(frontPID: frontPID, screens: screens)
                DispatchQueue.main.async {
                    guard self.generation == ticket, self.last != value else { return }
                    self.last = value
                    Log.line("fullscreen displays=\(value.sorted()) frontmost=\(frontPID.map(String.init) ?? "none")")
                    self.onChange?(value)
                }
            }
        }
    }

    private static func isFullscreen(frontPID: pid_t?, screens: [(UInt32, CGRect)]) -> Set<UInt32> {
        var result: Set<UInt32> = []
        // Private, optional: a full-screen space covers every display's glass
        // for our purposes. If Apple removes it we use the public heuristic.
        if let getSpace, let spaceType {
            let type = spaceType(0, getSpace())
            Log.line("active space type=\(type)")
            if type == 1 || type == 2 { return Set(screens.map { $0.0 }) }
        }
        guard let frontPID,
              frontPID != ProcessInfo.processInfo.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return result }

        for (id, frame) in screens {
            let covers = list.contains { info in
                guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid == frontPID,
                      let bounds = info[kCGWindowBounds as String] as? [String: Any],
                      let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary)
                else { return false }
                let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? -1
                let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.floatValue ?? 0
                // CGWindow bounds are top-left origin; NSScreen is bottom-left.
                let appKitRect = CGRect(
                    x: rect.origin.x,
                    y: frame.height - rect.origin.y - rect.height,
                    width: rect.width, height: rect.height
                )
                let coverage = (appKitRect.width * appKitRect.height) / (frame.width * frame.height)
                return layer <= 0 && alpha > 0.5 && coverage >= 0.95 &&
                    abs(appKitRect.origin.x - frame.origin.x) < 2 &&
                    appKitRect.origin.y >= frame.origin.y - 2 &&
                    appKitRect.origin.y <= frame.origin.y + 32
            }
            if covers { result.insert(id) }
        }
        return result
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

extension NSScreen {
    var displayID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
