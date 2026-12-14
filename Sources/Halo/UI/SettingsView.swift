import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var history: ChatHistoryStore
    var usage: PlanUsage?
    let close: () -> Void
    @State private var cliPath: String?
    @State private var account: AccountStatus?
    @State private var accountBusy = false
    @State private var confirmLogout = false
    @State private var pollTask: Task<Void, Never>?
    @State private var customModel = ""
    @State private var confirmClear = false
    @State private var axTrusted = SelectionReader.isTrusted

    var body: some View {
        OverlayPanel(title: "Settings", close: close) {
            VStack(alignment: .leading, spacing: 20) {
                section("Model") {
                    Picker("", selection: $settings.model) {
                        ForEach(SettingsStore.modelPresets, id: \.id) { Text($0.label).tag($0.id) }
                        if !SettingsStore.modelPresets.contains(where: { $0.id == settings.model }) {
                            Text(settings.model).tag(settings.model)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    HStack(spacing: 6) {
                        TextField("Full model name, e.g. claude-opus-5-5", text: $customModel)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                            .onSubmit(applyCustomModel)
                        Button("Use", action: applyCustomModel)
                            .disabled(customModel.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Text("Applies from your next message, including in an open chat.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                section("Permissions") {
                    Picker("", selection: $settings.permissionMode) {
                        ForEach(PermissionMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text(settings.permissionMode.explanation)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                section("Appearance") {
                    Picker("", selection: $settings.theme) {
                        ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                section("Account") { accountSection }

                section("Usage") { UsageDetails(usage: usage) }

                section("General") {
                    Toggle("Launch Halo at login", isOn: $settings.launchAtLogin)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 12.5))
                    if let error = settings.loginItemError {
                        Text(error).font(.system(size: 11)).foregroundStyle(.orange)
                    }
                }

                section("Screen") { screenSection }

                section("Shortcut") {
                    HStack {
                        Text("Show / hide Halo").font(.system(size: 12.5))
                        Spacer()
                        Text("⌘ ⇧ Space")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Theme.surfaceStrong))
                    }
                }

                section("History") {
                    HStack {
                        Text("\(history.chats.count) saved chat\(history.chats.count == 1 ? "" : "s")")
                            .font(.system(size: 12.5))
                        Spacer()
                        if confirmClear {
                            Button("Cancel") { confirmClear = false }
                            Button("Delete all", role: .destructive) {
                                history.deleteAll()
                                confirmClear = false
                            }
                        } else {
                            Button("Clear history…") { confirmClear = true }
                                .disabled(history.chats.isEmpty)
                        }
                    }
                    .controlSize(.small)
                }
            }
        }
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            axTrusted = SelectionReader.isTrusted
        }
        .onAppear {
            refreshPath()
            refreshAccount()
        }
        .onDisappear { pollTask?.cancel() }
    }

    // MARK: Screen

    @ViewBuilder
    private var screenSection: some View {
        Toggle("Use selected text", isOn: $settings.useSelectedText)
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 12.5))
        Text("Text you've selected in any app is attached when you open Halo with ⌘⇧Space.")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        if settings.useSelectedText && !axTrusted {
            permissionRow("Needs Accessibility access.") {
                SelectionReader.requestAccess()
                SelectionReader.openSettings()
            }
        }
    }

    private func permissionRow(_ text: String, open: @escaping () -> Void) -> some View {
        HStack {
            Text(text).font(.system(size: 11.5)).foregroundStyle(.orange)
            Spacer()
            Button("Open Settings…", action: open).controlSize(.small)
        }
    }

    // MARK: Account

    @ViewBuilder
    private var accountSection: some View {
        HStack(spacing: 8) {
            Circle().fill(statusColor).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 1) {
                Text(statusTitle).font(.system(size: 12.5))
                if let subtitle = statusSubtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if accountBusy { ProgressView().controlSize(.small) }
        }

        if cliPath != nil {
            HStack(spacing: 8) {
                if account?.loggedIn == true {
                    if confirmLogout {
                        Text("Log out of Claude Code on this Mac?").font(.system(size: 11.5)).foregroundStyle(.secondary)
                        Spacer()
                        Button("Cancel") { confirmLogout = false }
                        Button("Log out", role: .destructive) { logout() }
                    } else {
                        Button("Switch account…", action: login)
                        Button("Log out…") { confirmLogout = true }
                        Spacer()
                    }
                } else {
                    Button("Log in with Claude…", action: login)
                        .buttonStyle(.borderedProminent)
                    Spacer()
                }
            }
            .controlSize(.small)
            if confirmLogout {
                Text("This also signs out the `claude` command in Terminal.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }

        DisclosureGroup("Claude Code location") {
            VStack(alignment: .leading, spacing: 6) {
                Text(cliPath ?? "Not found. Install Claude Code from claude.com/claude-code.")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                TextField("Custom path to claude (optional)", text: $settings.claudePathOverride)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onSubmit { refreshPath(); refreshAccount() }
            }
            .padding(.top, 4)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
    }

    private var statusColor: Color {
        if cliPath == nil { return .orange }
        guard let account else { return .gray }
        return account.loggedIn ? .green : .orange
    }

    private var statusTitle: String {
        if cliPath == nil { return "Claude Code not found" }
        guard let account else { return "Checking sign-in…" }
        return account.loggedIn ? (account.email ?? "Signed in") : "Not signed in"
    }

    private var statusSubtitle: String? {
        guard let account, account.loggedIn else { return nil }
        return [account.planLabel, account.organization].compactMap { $0 }.joined(separator: " · ")
    }

    private func refreshAccount() {
        let path = settings.claudePathOverride
        Task { @MainActor in
            account = await ClaudeAccount.status(claudePath: path)
        }
    }

    private func login() {
        confirmLogout = false
        guard ClaudeAccount.openLogin(claudePath: settings.claudePathOverride) else { return }
        // Watch for the sign-in to complete (up to 5 minutes) while Settings is open.
        pollTask?.cancel()
        let path = settings.claudePathOverride
        let before = account
        pollTask = Task { @MainActor in
            accountBusy = true
            defer { accountBusy = false }
            for _ in 0..<150 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if Task.isCancelled { return }
                let now = await ClaudeAccount.status(claudePath: path)
                if let now, now != before, now.loggedIn {
                    account = now
                    return
                }
            }
        }
    }

    private func logout() {
        confirmLogout = false
        let path = settings.claudePathOverride
        Task { @MainActor in
            accountBusy = true
            _ = await ClaudeAccount.logout(claudePath: path)
            account = await ClaudeAccount.status(claudePath: path)
            accountBusy = false
        }
    }

    private func applyCustomModel() {
        let trimmed = customModel.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        settings.model = trimmed
        customModel = ""
    }

    private func refreshPath() {
        let override = settings.claudePathOverride
        DispatchQueue.global(qos: .userInitiated).async {
            let path = ClaudeLocator.locate(override: override)?.path
            DispatchQueue.main.async { cliPath = path }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }
}
