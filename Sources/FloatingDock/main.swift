import AppKit

if CommandLine.arguments.dropFirst().first == IconDecoder.argument { IconDecoder.runHelper() }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
