import ApplicationServices
import CoreGraphics

/// Thin, typed wrappers around the Accessibility C API.
enum AX {
    /// Hung apps must not freeze Amainar.
    static let messagingTimeout: Float = 0.25

    /// Applies `messagingTimeout` to every element in this process. Call once at launch, before any other AX call.
    /// Set on one element, a timeout covers only that element, not the windows read from it, which would keep
    /// the system default (1.5 s per call on macOS 27).
    static func limitWaitingForHungApps() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), messagingTimeout)
    }

    static func application(pid: pid_t) -> AXUIElement {
        AXUIElementCreateApplication(pid)
    }

    static func rawValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        rawValue(element, attribute) as? String
    }

    static func bool(_ element: AXUIElement, _ attribute: String) -> Bool? {
        (rawValue(element, attribute) as? NSNumber)?.boolValue
    }

    static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = rawValue(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    static func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        guard let array = rawValue(element, attribute) as? [AnyObject] else { return [] }
        return array.compactMap { item in
            CFGetTypeID(item) == AXUIElementGetTypeID() ? (item as! AXUIElement) : nil
        }
    }

    static func frame(_ element: AXUIElement) -> CGRect? {
        guard let positionValue = rawValue(element, kAXPositionAttribute),
              let sizeValue = rawValue(element, kAXSizeAttribute),
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return nil }
        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &position),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: position, size: size)
    }

    /// The display a window is mostly on (its center), for Macs where each display has its own desktops.
    static func display(of window: AXUIElement) -> CGDirectDisplayID? {
        guard let frame = frame(window) else { return nil }
        var display = CGDirectDisplayID()
        var count: UInt32 = 0
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard CGGetDisplaysWithPoint(center, 1, &display, &count) == .success, count > 0 else { return nil }
        return display
    }

    static func isStandardWindow(_ element: AXUIElement) -> Bool {
        string(element, kAXRoleAttribute) == kAXWindowRole && string(element, kAXSubroleAttribute) == kAXStandardWindowSubrole
    }

    /// Standard windows of an app on the current desktop (AX doesn't report other Spaces), plus minimized ones.
    static func standardWindows(ofAppWithPID pid: pid_t) -> [AXUIElement] {
        elements(application(pid: pid), kAXWindowsAttribute).filter(isStandardWindow)
    }

    static func focusedWindow(ofAppWithPID pid: pid_t) -> AXUIElement? {
        element(application(pid: pid), kAXFocusedWindowAttribute)
    }

    static func isAlive(_ element: AXUIElement) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) != .invalidUIElement
    }

    @discardableResult
    static func set(_ element: AXUIElement, _ attribute: String, _ value: Bool) -> Bool {
        AXUIElementSetAttributeValue(element, attribute as CFString, value as CFBoolean) == .success
    }

    @discardableResult
    static func perform(_ element: AXUIElement, _ action: String) -> Bool {
        AXUIElementPerformAction(element, action as CFString) == .success
    }
}
