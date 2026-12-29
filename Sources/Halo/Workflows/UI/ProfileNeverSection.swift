import SwiftUI

/// Things the agents must never write, with a box to try a sentence against them.
struct ProfileNeverSection: View {
    @ObservedObject var store: WorkflowStore
    let ui: WorkflowUIState
    let flush: () -> Void
    @State private var phrase = ""
    @State private var sample = ""
    @State private var hits: [String]?

    private let presets = [("teamSize", "Team size"), ("leavingJob", "Leaving a job"), ("prCounts", "Pull request counts")]

    var body: some View {
        ProfileSection(title: "Never mention", help: "Checked before any form or email is handed to you.") {
            ForEach(presets, id: \.0) { id, label in
                Toggle(label, isOn: Binding(
                    get: { store.profile.neverPresets.contains(id) },
                    set: { on in
                        store.profile.neverPresets.removeAll { $0 == id }
                        if on { store.profile.neverPresets.append(id) }
                    }))
                    .font(.system(size: 12.5))
            }
            ForEach(store.profile.neverPhrases, id: \.self) { item in
                HStack {
                    Text(item).font(.system(size: 12.5))
                    Spacer()
                    IconButton(systemName: "minus.circle", help: "Remove \(item)") {
                        store.profile.neverPhrases.removeAll { $0 == item }
                    }
                    .accessibilityLabel("Remove \(item)")
                }
            }
            HStack(spacing: 8) {
                TextField("Word, phrase or name", text: $phrase)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addPhrase)
                Button("Add", action: addPhrase).buttonStyle(SecondaryButtonStyle())
            }
            Divider().opacity(0.35)
            TextField("Try a sentence", text: $sample, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
            if let hits, !sample.isEmpty {
                Label(hits.isEmpty ? "Nothing would be blocked" : "Blocked: \(hits.joined(separator: ", "))",
                      systemImage: hits.isEmpty ? "checkmark.circle" : "xmark.octagon")
                    .font(.system(size: 11.5))
                    .foregroundStyle(hits.isEmpty ? Color.green : .orange)
            }
        }
        .font(.system(size: 12.5))
        .task(id: [sample] + store.profile.neverPresets + store.profile.neverPhrases) {
            hits = nil
            guard !sample.isEmpty, !ui.isSnapshot else { return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            flush() // the check reads the saved rules
            let result = await store.lintTest(sample)
            if !Task.isCancelled { hits = result }
        }
    }

    private func addPhrase() {
        let value = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if !store.profile.neverPhrases.contains(value) { store.profile.neverPhrases.append(value) }
        phrase = ""
    }
}
