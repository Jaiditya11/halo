import SwiftUI

private func usageColor(_ u: Double) -> Color {
    u >= 0.95 ? .red : (u >= 0.8 ? .orange : Theme.accent)
}

private func resetText(_ date: Date?) -> String? {
    guard let date else { return nil }
    if date < Date() { return "Reset" }
    let f = DateFormatter()
    f.timeStyle = .short
    f.dateStyle = Calendar.current.isDateInToday(date) ? .none : .medium
    return "Resets \(f.string(from: date))"
}

/// Compact header meter: a ring + percent for the limit closest to running out.
struct UsageBadge: View {
    let usage: PlanUsage?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let u = usage?.tightest?.window.utilization
        Button(action: action) {
                HStack(spacing: 4) {
                    ZStack {
                        Circle().stroke(Theme.hairline, lineWidth: 2)
                        if let u {
                            Circle().trim(from: 0, to: max(u, 0.02))
                                .stroke(usageColor(u), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                    }
                    .frame(width: 11, height: 11)
                    Text(u.map { "\(Int(($0 * 100).rounded()))%" } ?? "Usage")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(u.map { $0 >= 0.8 ? usageColor($0) : Color.secondary } ?? .secondary)
                }
                .padding(.horizontal, 6)
                .frame(height: 22)
                .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? Theme.surfaceStrong : .clear))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(tooltip)
    }

    private var tooltip: String {
        guard let usage else { return "Plan usage: shows after your next reply" }
        return usage.windows.sorted { $0.key < $1.key }.map { name, w in
            "\(PlanUsage.label(for: name)): \(Int((w.utilization * 100).rounded()))%" +
                (resetText(w.resetsAt).map { " · \($0)" } ?? "")
        }.joined(separator: "\n")
    }
}

/// Bars for each plan window, shown in Settings.
struct UsageDetails: View {
    let usage: PlanUsage?

    var body: some View {
        if let usage {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(usage.windows.sorted { $0.key < $1.key }, id: \.key) { name, window in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(PlanUsage.label(for: name)).font(.system(size: 12.5))
                            Spacer()
                            Text("\(Int((window.utilization * 100).rounded()))%")
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundStyle(window.utilization >= 0.8 ? usageColor(window.utilization) : .secondary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.surfaceStrong)
                                Capsule().fill(usageColor(window.utilization))
                                    .frame(width: max(4, geo.size.width * window.utilization))
                            }
                        }
                        .frame(height: 5)
                        if let reset = resetText(window.resetsAt) {
                            Text(reset).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }
                Text("Updated \(usage.updatedAt.formatted(.relative(presentation: .named))) · refreshes with each reply")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        } else {
            Text("Shows after your next message.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }
}

/// Small ring by the send button showing how full this chat's context window is.
struct ContextRing: View {
    let context: ContextUsage
    @State private var hovering = false

    private var color: Color {
        context.fraction >= 0.9 ? .red : (context.fraction >= 0.7 ? .orange : Color.secondary)
    }

    var body: some View {
        HStack(spacing: 4) {
            if hovering {
                Text("\(Int((context.fraction * 100).rounded()))%")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            ZStack {
                Circle().stroke(Theme.hairline, lineWidth: 2)
                Circle().trim(from: 0, to: max(context.fraction, 0.015))
                    .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 14, height: 14)
        }
        .frame(height: 26)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
        .help("Context: \(ContextUsage.format(context.usedTokens)) of \(ContextUsage.format(context.windowTokens)) tokens used in this chat (\(Int((context.fraction * 100).rounded()))%)")
    }
}
