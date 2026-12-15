import AppKit
import Carbon.HIToolbox
import Sparkle

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsStore()
    private lazy var store = ConversationStore(client: ClaudeCodeClient(), settings: settings, history: ChatHistoryStore())
    private var panelController: PanelController!
    private var statusItem: NSStatusItem!
    private let hotKey = HotKeyManager()

    /// Sparkle checks SUFeedURL once a day and offers new versions. Builds made without
    /// HALO_SITE_URL keep the "SITE_URL" placeholder, so they never start the updater.
    private static let updatesConfigured: Bool = {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
        return feed.hasPrefix("https://")
    }()
    private let updater = SPUStandardUpdaterController(startingUpdater: AppDelegate.updatesConfigured,
                                                       updaterDelegate: nil, userDriverDelegate: nil)

    func applicationDidFinishLaunching(_ notification: Notification) {
        panelController = PanelController(store: store, settings: settings)
        setUpStatusItem()
        setUpMainMenu()
        settings.enableLaunchAtLoginOnFirstRun()

        let registered = hotKey.register(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey | shiftKey)) { [weak self] in
            guard let self else { return }
            if !self.panelController.toggleWillHide { self.captureSelection() }
            self.panelController.toggle()
        }
        if !registered {
            store.systemNotice = "⌘⇧Space is already used by another app. Open Halo from the menu bar."
        }
        panelController.show()
    }

    private var askedForAccessibilityThisLaunch = false

    /// Picks up the text selected in the app the user is in, before Halo takes focus.
    private func captureSelection() {
        guard settings.useSelectedText else { return }
        guard SelectionReader.isTrusted else {
            // Once per launch, ask macOS (this also puts Halo in the Accessibility list).
            if !askedForAccessibilityThisLaunch {
                askedForAccessibilityThisLaunch = true
                SelectionReader.requestAccess()
            } else {
                store.systemNotice = "To pick up selected text, turn Halo on in System Settings → Privacy & Security → Accessibility (or switch it off in Halo's Settings → Screen)."
            }
            return
        }
        store.selection = SelectionReader.selectedText() ?? SelectionReader.selectedTextViaCopy()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController.show()
        return false
    }

    // MARK: Key equivalents

    /// Halo has no visible menu bar, but ⌘V/⌘C/⌘X/⌘A/⌘Z are dispatched through the main menu.
    /// Without an Edit menu those shortcuts do nothing, so install one (never shown for an accessory app).
    private func setUpMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Halo")
        appMenu.addItem(withTitle: "Hide Halo", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit Halo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        let plain = edit.addItem(withTitle: "Paste and Match Style",
                                 action: #selector(NSTextView.pasteAsPlainText(_:)), keyEquivalent: "v")
        plain.keyEquivalentModifierMask = [.command, .option, .shift]
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        NSApp.mainMenu = main
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = HaloMark.menuBarImage()
            button.toolTip = "Halo"
        }
        let menu = NSMenu()
        menu.addItem(item("Show Halo", #selector(showPanel), key: " ", modifiers: [.command, .shift]))
        menu.addItem(item("New Chat", #selector(newChat), key: "n"))
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        if Self.updatesConfigured {
            let check = NSMenuItem(title: "Check for Updates…",
                                   action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
            check.target = updater
            menu.addItem(check)
        }
        menu.addItem(.separator())
        menu.addItem(item("Quit Halo", #selector(quit), key: "q"))
        statusItem.menu = menu
    }

    private func item(_ title: String, _ action: Selector, key: String, modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = self
        return item
    }

    @objc private func showPanel() { panelController.show() }
    @objc private func newChat() { store.newChat(); panelController.show() }
    @objc private func openSettings() { store.overlay = .settings; panelController.show() }
    @objc private func quit() { NSApp.terminate(nil) }
}
