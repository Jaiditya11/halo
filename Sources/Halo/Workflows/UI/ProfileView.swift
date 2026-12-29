import SwiftUI

struct ProfileView: View {
    @ObservedObject var store: WorkflowStore
    @ObservedObject var ui: WorkflowUIState
    /// Edits waiting to be written; saving also regenerates the agents' files.
    @State private var pendingSave: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if store.isFillingProfile {
                    Banner(icon: "sparkles", tint: Theme.accent, title: "Claude is filling in your profile from your resume",
                           message: "This takes up to a minute. You can change anything afterwards.") { ProgressView().controlSize(.small) }
                } else if !store.profile.isUsable {
                    Banner(icon: "person.crop.circle", tint: Theme.accent, title: "Start with your profile",
                           message: "Agents need your name, email and a few facts before they can write anything.") { EmptyView() }
                }
                ProfileRunSection(store: store)
                ProfileSetupSection(store: store, ui: ui)
                ProfileFields(profile: $store.profile)
                ProfileNeverSection(store: store, ui: ui, flush: flush)
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            // AppKit would select the first field's text, and the next key would wipe it.
            DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) }
        }
        .onChange(of: store.profile) {
            pendingSave?.cancel()
            pendingSave = Task {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { flush() }
            }
        }
        .onDisappear(perform: flush)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in flush() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in flush() }
    }

    private func flush() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        store.saveProfile()
    }
}

/// A titled group of the profile form.
struct ProfileSection<Content: View>: View {
    let title: String
    var help: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            if let help {
                Text(help).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) { content }.workflowCard()
        }
    }
}
