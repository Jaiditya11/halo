import AppKit
import Carbon.HIToolbox
import Combine
import Sparkle

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, SPUUpdaterDelegate {
    private let settings = SettingsStore()
    private lazy var store = ConversationStore(client: ClaudeCodeClient(), settings: settings, history: ChatHistoryStore())
    private var panelController: PanelController!
    private var statusItem: NSStatusItem!
    private let hotKey = HotKeyManager()
    /// Owned here, not by its window, so a run survives the window closing.
    private lazy var workflows: WorkflowStore = WorkflowStore(client: ClaudeCodeClient(), settings: settings)
    private var workflowObserver: AnyCancellable?
    private let workflowStatusItem = NSMenuItem()
    private lazy var stopAgentsItem: NSMenuItem = item("Stop all agents", #selector(stopAllAgents), key: "")
    private var showsActiveIcon = false
    /// Sparkle's relaunch, held back until the run ends.
    private var postponedRelaunch: (() -> Void)?

    /// Sparkle checks SUFeedURL once a day and offers new versions. Builds made without
    /// HALO_SITE_URL keep the "SITE_URL" placeholder, so they never start the updater.
    private static let updatesConfigured: Bool = {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
        return feed.hasPrefix("https://")
    }()
    /// Lazy so that snapshot mode never starts it.
    private lazy var updater: SPUStandardUpdaterController = SPUStandardUpdaterController(startingUpdater: AppDelegate.updatesConfigured,
                                                            updaterDelegate: self, userDriverDelegate: nil)

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let directory = WorkflowSnapshot.requestedDirectory {
            exit(WorkflowSnapshot.render(to: directory) ? 0 : 1)
        }
        WorkflowWindowController.shared.settings = settings
        panelController = PanelController(store: store, settings: settings)
        WorkflowWindowController.shared.openFromChat = { [weak self] in
            // The panel floats above other windows, so it steps aside first.
            self?.panelController.hide { self?.openWorkflows() }
        }
        setUpStatusItem()
        setUpMainMenu()
        observeWorkflows()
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
        if WorkflowWindowController.shared.isOpen {
            openWorkflows()
        } else {
            panelController.show()
        }
        return false
    }

    // MARK: Workflows

    private func observeWorkflows() {
        // objectWillChange fires before the value changes, so read on the next turn.
        workflowObserver = workflows.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.workflowsChanged() } }
    }

    private func workflowsChanged() {
        let running = workflows.isRunning
        if running != showsActiveIcon {
            showsActiveIcon = running
            statusItem.button?.image = running ? WorkflowStatusIcon.activeImage() : HaloMark.menuBarImage()
            statusItem.button?.toolTip = running ? "Halo: agents are running" : "Halo"
        }
        updateWorkflowMenuItems()
        if !running, let relaunch = postponedRelaunch {
            postponedRelaunch = nil
            relaunch()
        }
    }

    private func updateWorkflowMenuItems() {
        let line = workflows.statusLine
        workflowStatusItem.title = line ?? ""
        workflowStatusItem.isHidden = line == nil
        stopAgentsItem.isHidden = !workflows.isRunning
    }

    func menuNeedsUpdate(_ menu: NSMenu) { updateWorkflowMenuItems() }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard workflows.isRunning else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Agents are still running"
        alert.informativeText = "Quitting stops them. Unfinished jobs can be resumed next time."
        alert.addButton(withTitle: "Keep running")
        alert.addButton(withTitle: "Stop and quit")
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        workflows.stopAll()
        // Give the agent processes a moment to be told to stop.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    nonisolated func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                             untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        MainActor.assumeIsolated {
            guard workflows.isRunning else { return false }
            postponedRelaunch = installHandler
            return true
        }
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
        appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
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
        menu.addItem(item("Workflows…", #selector(openWorkflows), key: ""))
        workflowStatusItem.isEnabled = false
        workflowStatusItem.isHidden = true
        stopAgentsItem.isHidden = true
        menu.addItem(workflowStatusItem)
        menu.addItem(stopAgentsItem)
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
        menu.delegate = self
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
    @objc private func openWorkflows() { WorkflowWindowController.shared.show(store: workflows) }
    @objc private func stopAllAgents() { workflows.stopAll() }
    @objc private func quit() { NSApp.terminate(nil) }
}
