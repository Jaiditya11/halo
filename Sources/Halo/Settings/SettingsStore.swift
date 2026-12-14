import Foundation

/// User preferences (UserDefaults). No secrets live here: auth belongs to Claude Code.
@MainActor
final class SettingsStore: ObservableObject {
    static let modelPresets: [(id: String, label: String)] = [
        ("opus", "Opus"),
        ("sonnet", "Sonnet"),
        ("haiku", "Haiku"),
    ]

    static func label(for model: String) -> String {
        modelPresets.first { $0.id == model }?.label ?? model
    }

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }
    @Published var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }
    @Published var permissionMode: PermissionMode {
        didSet { defaults.set(permissionMode.rawValue, forKey: Keys.permissionMode) }
    }
    /// Mirrors the system Login Items entry.
    @Published var launchAtLogin: Bool = LoginItem.isEnabled {
        didSet {
            guard launchAtLogin != LoginItem.isEnabled else { return }
            do { try LoginItem.set(launchAtLogin) } catch {
                loginItemError = "Couldn't change Login Items: \(error.localizedDescription)"
                launchAtLogin = LoginItem.isEnabled
            }
        }
    }
    @Published var loginItemError: String?

    /// Attach the text selected in the frontmost app when Halo is summoned with the shortcut.
    @Published var useSelectedText: Bool {
        didSet { defaults.set(useSelectedText, forKey: Keys.useSelectedText) }
    }
    /// The Accessibility prompt is shown once automatically; after that it's in Settings.
    var didAskForAccessibility: Bool {
        get { defaults.bool(forKey: Keys.didAskForAccessibility) }
        set { defaults.set(newValue, forKey: Keys.didAskForAccessibility) }
    }

    /// Turns launch-at-login on the first time Halo runs; after that the user's choice stands.
    func enableLaunchAtLoginOnFirstRun() {
        guard !defaults.bool(forKey: Keys.didSetUpLoginItem) else { return }
        defaults.set(true, forKey: Keys.didSetUpLoginItem)
        launchAtLogin = true
    }

    /// Optional explicit path to the `claude` binary.
    @Published var claudePathOverride: String {
        didSet { defaults.set(claudePathOverride, forKey: Keys.claudePath) }
    }

    private let defaults = UserDefaults.standard
    private enum Keys {
        static let model = "model"
        static let claudePath = "claudePath"
        static let theme = "theme"
        static let permissionMode = "permissionMode"
        static let didSetUpLoginItem = "didSetUpLoginItem"
        static let useSelectedText = "useSelectedText"
        static let didAskForAccessibility = "didAskForAccessibility"
    }

    init() {
        model = defaults.string(forKey: Keys.model) ?? "opus"
        theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .translucent
        permissionMode = PermissionMode(rawValue: defaults.string(forKey: Keys.permissionMode) ?? "") ?? .ask
        claudePathOverride = defaults.string(forKey: Keys.claudePath) ?? ""
        useSelectedText = defaults.object(forKey: Keys.useSelectedText) as? Bool ?? true
    }

    /// Where Claude Code runs and where attachments are staged.
    nonisolated static var workspaceURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Halo/Workspace", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
