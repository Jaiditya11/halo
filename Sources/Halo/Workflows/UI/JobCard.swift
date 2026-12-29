import SwiftUI

struct JobCard: View {
    let job: Job
    let isSelected: Bool
    let isOpen: Bool
    /// Nil when the job can't be picked for a run.
    let toggle: (() -> Void)?
    let open: () -> Void
    @State private var hovering = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.company).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Text(job.role).font(.system(size: 12.5)).lineLimit(2)
                }
                Spacer(minLength: 0)
                if let toggle {
                    Button(action: toggle) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 16))
                            .foregroundStyle(isSelected ? Theme.accent : Color.secondary.opacity(hovering ? 1 : 0.5))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(isSelected ? "Remove from run" : "Add to run")
                    .accessibilityLabel("\(isSelected ? "Remove" : "Add") \(job.company) \(isSelected ? "from" : "to") run")
                }
            }
            Text([job.location, job.pay].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(job.fitNote ?? "")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
            HStack {
                Pill(text: job.status.label, tint: job.status.tint)
                Spacer()
                Text(WorkflowFormat.posted(job.postedOn))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .workflowCard(highlighted: isSelected || isOpen)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(hovering ? Theme.surface : .clear))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(Theme.accent, lineWidth: 2)
            .padding(-3)
            .opacity(focused ? 1 : 0))
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.return) { open(); return .handled }
        .onKeyPress(.space) {
            guard let toggle else { return .ignored }
            toggle()
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Show details", open)
    }
}
