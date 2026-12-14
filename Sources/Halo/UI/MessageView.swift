import SwiftUI

struct MessageView: View {
    let message: ChatMessage
    let activity: String?

    var body: some View {
        switch message.role {
        case .user:
            VStack(alignment: .trailing, spacing: 6) {
                if let files = message.attachments, !files.isEmpty {
                    HStack(spacing: 6) {
                        Spacer(minLength: 40)
                        ForEach(files) { AttachmentChip(attachment: $0) }
                    }
                }
                if let quote = message.quote {
                    HStack {
                        Spacer(minLength: 60)
                        SelectionChip(text: quote).frame(maxWidth: 280)
                    }
                }
                if !message.text.isEmpty {
                    HStack {
                        Spacer(minLength: 60)
                        Text(message.text)
                            .font(.system(size: 13.5))
                            .textSelection(.enabled)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceStrong))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        case .assistant:
            VStack(alignment: .leading, spacing: 8) {
                let thinkingLive = message.isStreaming && message.text.isEmpty
                if let thinking = message.thinking, !thinking.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ThinkingView(text: thinking, isLive: thinkingLive)
                } else if thinkingLive {
                    StreamingIndicator(label: activity)
                }
                if !message.text.isEmpty {
                    MarkdownView(text: message.text, idPrefix: message.id.uuidString)
                }
                if message.isStreaming && !message.text.isEmpty && activity != nil {
                    StreamingIndicator(label: activity)
                }
                if let error = message.error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.orange.opacity(0.9))
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct StreamingIndicator: View {
    let label: String?
    @State private var phase = false

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 5, height: 5)
                        .opacity(phase ? 1 : 0.25)
                        .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(i) * 0.18), value: phase)
                }
            }
            if let label {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { phase = true }
    }
}

/// Claude's summarised reasoning: streams live (newest lines) while thinking,
/// then folds into a "Thought process" row you can expand.
struct ThinkingView: View {
    let text: String
    let isLive: Bool
    @State private var expanded = false

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Last few lines, so the live view stays compact.
    private var tail: String {
        let lines = trimmed.split(separator: "\n", omittingEmptySubsequences: true)
        return lines.suffix(4).joined(separator: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                    Text(isLive ? "Thinking" : "Thought process")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    if isLive { StreamingIndicator(label: nil).scaleEffect(0.75) }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded || isLive {
                Text(expanded ? trimmed : tail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2.5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 1).fill(Theme.hairline).frame(width: 2)
                    }
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: expanded)
        .animation(.easeOut(duration: 0.2), value: isLive)
    }
}
