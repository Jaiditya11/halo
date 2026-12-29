import SwiftUI

/// Follows the theme chosen in Settings.
struct WorkflowThemedRoot: View {
    let store: WorkflowStore
    @ObservedObject var settings: SettingsStore
    let ui: WorkflowUIState

    var body: some View {
        WorkflowRootView(store: store, ui: ui, theme: settings.theme)
    }
}

struct WorkflowRootView: View {
    @ObservedObject var store: WorkflowStore
    @ObservedObject var ui: WorkflowUIState
    let theme: AppTheme
    static let headerHeight: CGFloat = 48

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.35)
            if let notice = store.notice {
                Banner(icon: "exclamationmark.circle", tint: .orange, title: notice) {
                    IconButton(systemName: "xmark", help: "Dismiss") { store.notice = nil }
                        .accessibilityLabel("Dismiss notice")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            // A warning raised while another tab is open must still be seen.
            if ui.tab != .run, let warning = store.warning {
                UsageWarningBanner(store: store, warning: warning)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.windowFill(theme) ?? .clear)
        .environment(\.haloTheme, theme)
        .tint(Theme.accent)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var content: some View {
        switch ui.tab {
        case .jobs: JobBoardView(store: store, ui: ui)
        case .run: RunView(store: store, ui: ui)
        case .applications: ApplicationsView(store: store, ui: ui)
        case .profile: ProfileView(store: store, ui: ui)
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            HaloMark(size: 14)
            Text("Workflows")
                .font(.system(size: 13, weight: .semibold))
                .fixedSize()
                .padding(.leading, 4)
            BetaTag()
                .padding(.leading, 4)
                .padding(.trailing, 12)
            ForEach(Array(WorkflowTab.allCases.enumerated()), id: \.element) { index, tab in
                TabButton(title: tab.label, count: count(tab), selected: ui.tab == tab) { ui.tab = tab }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
            Spacer()
            HeaderUsage(usage: store.usage) { ui.tab = .run }
                .task {
                    while !Task.isCancelled {
                        store.refreshUsage()
                        try? await Task.sleep(nanoseconds: 15_000_000_000)
                    }
                }
                .padding(.trailing, 6)
                .layoutPriority(1)
            if store.isRunning && ui.tab != .run {
                Button("Stop all") { store.stopAll() }
                    .buttonStyle(SecondaryButtonStyle(tint: .red))
                    .fixedSize()
                    .help("Stop every agent")
            }
            IconButton(systemName: ui.isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                       help: ui.isFullScreen ? "Leave full screen (⌃⌘F)" : "Full screen (⌃⌘F)") {
                WorkflowWindowController.shared.toggleFullScreen()
            }
            .keyboardShortcut("f", modifiers: [.command, .control])
        }
        .padding(.leading, ui.isFullScreen ? 16 : 80) // clear of the traffic lights, which full screen hides
        .padding(.trailing, 16)
        .frame(height: Self.headerHeight)
        .background(WindowDragArea())
    }

    private func count(_ tab: WorkflowTab) -> Int? {
        switch tab {
        case .jobs: return store.jobs.filter { $0.status == .new }.count
        case .run: return store.agents.filter(\.isActive).count
        case .applications: return store.jobs.filter(ApplicationsView.isApplication).count
        case .profile: return nil
        }
    }
}

/// How much of the Claude plan is used, on every tab. Opens Run, which has the details.
private struct HeaderUsage: View {
    let usage: PlanUsage?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            // Drops the bars, then the weekly figure, rather than squeezing the tabs.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { meter("5-hour", "five_hour"); meter("Weekly", "seven_day") }
                HStack(spacing: 12) { meter("5-hour", "five_hour", bar: false); meter("Weekly", "seven_day", bar: false) }
                meter("5-hour", "five_hour", bar: false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("How much of your Claude plan is used, as of Claude's last reply")
    }

    private func meter(_ title: String, _ name: String, bar: Bool = true) -> some View {
        // A window that has since reset says nothing about now.
        let window = usage?.windows[name].flatMap { ($0.resetsAt ?? .distantFuture) > Date() ? $0 : nil }
        let value = window?.utilization ?? 0
        let text = window == nil ? "–" : "\(WorkflowFormat.percent(value))%"
        return HStack(spacing: 6) {
            Text(title).foregroundStyle(.secondary)
            if bar {
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surfaceStrong)
                    Capsule().fill(value >= 0.95 ? Color.red : (value >= 0.8 ? .orange : Theme.accent))
                        .frame(width: 36 * min(value, 1))
                }
                .frame(width: 36, height: 4)
            }
            Text(text).fontWeight(.semibold).monospacedDigit()
        }
        .font(.system(size: 11))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) Claude limit: \(window == nil ? "not known yet" : text)")
    }
}

private struct TabButton: View {
    let title: String
    let count: Int?
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(selected ? Theme.accent : .secondary)
                }
            }
            .foregroundStyle(selected || hovering ? .primary : .secondary)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Theme.surfaceStrong : (hovering ? Theme.surface : .clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
