import AppKit

/// Minimal main menu so standard shortcuts (⌘Q, ⌘W, copy/paste) work in Amainar's own windows.
@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: Copy.MenuBar.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        addSubmenu(appMenu, to: main)

        let edit = NSMenu(title: Copy.MenuItems.edit)
        edit.addItem(withTitle: Copy.MenuItems.undo, action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: Copy.MenuItems.redo, action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: Copy.MenuItems.cut, action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: Copy.MenuItems.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: Copy.MenuItems.paste, action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: Copy.MenuItems.selectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        addSubmenu(edit, to: main)

        let window = NSMenu(title: Copy.MenuItems.window)
        window.addItem(withTitle: Copy.MenuItems.close, action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        addSubmenu(window, to: main)

        return main
    }

    private static func addSubmenu(_ submenu: NSMenu, to menu: NSMenu) {
        let item = NSMenuItem()
        item.submenu = submenu
        menu.addItem(item)
    }
}
