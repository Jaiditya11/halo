import SwiftUI

/// Inline approval for an action Claude wants to take on the Mac.
struct PermissionCard: View {
    let prompt: PermissionPrompt
    let remaining: Int
    /// Workflow agents are approved one action at a time.
    var allowsAlways = true
    let answer: (_ allow: Bool, _ always: Bool) -> Void

    private var icon: String {
        switch prompt.toolName {
        case "Bash": return "terminal"
        case "Write", "Edit", "MultiEdit", "NotebookEdit": return "square.and.pencil"
        case "WebFetch", "WebSearch": return "globe"
        default: return "doc.text.magnifyingglass"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text(prompt.title)
                    .font(.system(size: 12.5, weight: .semibold))
                if remaining > 0 {
                    Text("+\(remaining) more")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            if let note = prompt.note {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if let detail = prompt.detail {
                ScrollView(.vertical) {
                    Text(detail)
                        .font(.system(size: 11.5, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(maxHeight: 90)
                .fixedSize(horizontal: false, vertical: true)
                .background(RoundedRectangle(cornerRadius: 7).fill(Theme.codeBackground))
            }
            HStack(spacing: 8) {
                Button("Deny") { answer(false, false) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                Spacer()
                if allowsAlways {
                    Button("Always allow") { answer(true, true) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Allow \(prompt.toolName) for the rest of this chat")
                }
                Button { answer(true, false) } label: {
                    Text("Allow")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 12))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceStrong))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.accent.opacity(0.35)))
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }
}
