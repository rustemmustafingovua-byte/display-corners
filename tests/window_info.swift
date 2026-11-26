import AppKit
import CoreGraphics
import Foundation

// Read-only probe: sharing state / layer / bounds of the agent's windows and
// the number of attached displays. Used by scripts/verify.sh.
let pid = Int32(CommandLine.arguments.dropFirst().first ?? "") ?? -1
var displayCount: UInt32 = 0
CGGetOnlineDisplayList(0, nil, &displayCount)
print("screens=\(NSScreen.screens.count) displays=\(displayCount)")
guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]] else { exit(1) }
var found = 0
for info in list {
    guard let owner = info[kCGWindowOwnerPID as String] as? pid_t, owner == pid else { continue }
    found += 1
    let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? -1
    let sharing = (info[kCGWindowSharingState as String] as? NSNumber)?.intValue ?? -1
    let bounds = info[kCGWindowBounds as String] as? [String: Any] ?? [:]
    let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) ?? .zero
    print("window layer=\(layer) sharing=\(sharing) w=\(Int(rect.width)) h=\(Int(rect.height))")
}
print("windows=\(found)")
