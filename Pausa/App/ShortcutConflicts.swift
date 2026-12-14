import AppKit
import ApplicationServices
import Carbon.HIToolbox
import KeyboardShortcuts

/// The shortcuts macOS reports as its own (System Settings › Keyboard › Keyboard Shortcuts), as they are now.
enum SystemShortcuts {
    static func current() -> Set<HotKey> {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr,
              let entries = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return Set(entries.compactMap { entry in
            // The keys of kHISymbolicHotKeyEnabled, kHISymbolicHotKeyCode and kHISymbolicHotKeyModifiers.
            guard (entry["kHISymbolicHotKeyEnabled"] as? Bool) == true,
                  let code = entry["kHISymbolicHotKeyCode"] as? Int, code != 0xFFFF,
                  let modifiers = entry["kHISymbolicHotKeyModifiers"] as? Int else { return nil }
            return HotKey(keyCode: code, carbonModifiers: modifiers)
        })
    }
}

/// A running app that shows the same shortcut in its menus. While Pausa runs, its global shortcut wins,
/// so the app loses it.
struct MenuConflict: Equatable, Sendable {
    /// Nil when the app can't be identified.
    let appName: String?
}

/// Looks for a shortcut in the menus of the apps running right now, through Accessibility (public API only).
/// Apps that aren't running, and other utilities' global shortcuts, can't be seen.
enum MenuConflicts {
    private struct Candidate: Sendable {
        let pid: pid_t
        let name: String?
    }

    @MainActor
    static func find(_ shortcut: KeyboardShortcuts.Shortcut) async -> MenuConflict? {
        guard AXIsProcessTrusted() else { return nil }
        let hotKey = HotKey(shortcut)
        let character = ShortcutText.keyName(shortcut).uppercased()
        let own = ProcessInfo.processInfo.processIdentifier
        let candidates = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != own }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
            .map { Candidate(pid: $0.processIdentifier, name: $0.localizedName) }

        let found = await withTaskGroup(of: (Int, Candidate)?.self) { group in
            for (index, candidate) in candidates.enumerated() {
                group.addTask {
                    menusContain(hotKey, character: character, pid: candidate.pid) ? (index, candidate) : nil
                }
            }
            var matches: [(Int, Candidate)] = []
            for await match in group { if let match { matches.append(match) } }
            return matches.min { $0.0 < $1.0 }?.1
        }
        return found.map { MenuConflict(appName: $0.name) }
    }

    /// Walks the app's menus (not the Apple menu, which every app shares) a few levels deep.
    private nonisolated static func menusContain(_ hotKey: HotKey, character: String, pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        guard let menuBar = element(app, kAXMenuBarAttribute) else { return false }
        var budget = 4000
        for item in children(menuBar).dropFirst() where search(item, hotKey, character, depth: 0, budget: &budget) {
            return true
        }
        return false
    }

    private nonisolated static func search(_ element: AXUIElement, _ hotKey: HotKey, _ character: String, depth: Int, budget: inout Int) -> Bool {
        budget -= 1
        guard budget > 0 else { return false }
        if matches(element, hotKey, character) { return true }
        guard depth < 4 else { return false }
        for child in children(element) where search(child, hotKey, character, depth: depth + 1, budget: &budget) {
            return true
        }
        return false
    }

    private nonisolated static func matches(_ item: AXUIElement, _ hotKey: HotKey, _ character: String) -> Bool {
        let virtualKey = number(item, kAXMenuItemCmdVirtualKeyAttribute)
        let char = string(item, kAXMenuItemCmdCharAttribute)
        guard virtualKey != nil || !(char ?? "").isEmpty else { return false }
        // kAXMenuItemCmdModifiers: 0 is ⌘ alone; bits add Shift (1), Option (2), Control (4) or remove ⌘ (8).
        let flags = number(item, kAXMenuItemCmdModifiersAttribute) ?? 0
        var modifiers = 0
        if flags & 8 == 0 { modifiers |= 256 }
        if flags & 1 != 0 { modifiers |= 512 }
        if flags & 2 != 0 { modifiers |= 2048 }
        if flags & 4 != 0 { modifiers |= 4096 }
        guard modifiers == hotKey.modifiers else { return false }
        if let virtualKey, virtualKey == hotKey.keyCode { return true }
        return char?.uppercased() == character
    }

    private nonisolated static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private nonisolated static func children(_ element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private nonisolated static func number(_ element: AXUIElement, _ attribute: String) -> Int? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return (value as? NSNumber)?.intValue
    }

    private nonisolated static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
