import AppKit

enum LaunchPolicy {
    static func isLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication || event.eventID == kAEReopenApplication else {
            return false
        }
        if event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            return true
        }
        // Session restoration can also reopen an app that was running at logout.
        return isLoginWindow(event.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value)
    }

    static func isLoginWindow(_ sender: pid_t?) -> Bool {
        guard let pid = sender, pid > 0 else { return false }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.loginwindow"
    }
}
