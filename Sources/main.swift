import AppKit

let application = NSApplication.shared
let delegate = StrideApp()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
