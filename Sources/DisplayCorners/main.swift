import AppKit
import Foundation

let debug = CommandLine.arguments.contains("--debug")
    || ProcessInfo.processInfo.environment["DISPLAY_CORNERS_DEBUG"] == "1"

Log.setup(debug: debug)

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let controller = CornerWindowController(debug: debug)
controller.start()

app.run()
