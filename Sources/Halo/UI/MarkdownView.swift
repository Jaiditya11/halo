import AppKit
import SwiftUI

// MARK: Model

enum MarkdownBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case code(language: String, code: String, closed: Bool)
    case list(items: [ListItem])
    case quote(String)
    case table(header: [String], rows: [[String]])
    case rule

    struct ListItem: Equatable {
        var depth: Int
        var marker: String // "•" or "1."
        var text: String
    }
}

/// Small block-level Markdown parser; inline syntax is handled by AttributedString.
/// Tolerates partial input, since it runs on every streaming update.
enum MarkdownParser {
    static func parse(_ source: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        let lines = source.components(separatedBy: "\n")
        var i = 0
        var paragraph: [String] = []

        func flushParagraph() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: "\n")))
                paragraph = []
            }
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Fenced code (an unterminated fence while streaming runs to the end)
            if trimmed.hasPrefix("```") {
                flushParagraph()
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var code: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[i]); i += 1
                }
                blocks.append(.code(language: language, code: code.joined(separator: "\n"), closed: i < lines.count))
                i += 1
                continue
            }

            if trimmed.isEmpty { flushParagraph(); i += 1; continue }

            // Heading
            if let level = headingLevel(trimmed) {
                flushParagraph()
                blocks.append(.heading(level: level, text: String(trimmed.dropFirst(level)).trimmingCharacters(in: .whitespaces)))
                i += 1; continue
            }

            // Rule
            if ["---", "***", "___"].contains(trimmed.replacingOccurrences(of: " ", with: "")) && paragraph.isEmpty {
                blocks.append(.rule); i += 1; continue
            }

            // Table: header row followed by a separator row
            if trimmed.hasPrefix("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                flushParagraph()
                let header = cells(trimmed)
                var rows: [[String]] = []
                i += 2
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(cells(lines[i].trimmingCharacters(in: .whitespaces))); i += 1
                }
                blocks.append(.table(header: header, rows: rows))
                continue
            }

            // Quote
            if trimmed.hasPrefix(">") {
                flushParagraph()
                var quote: [String] = []
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                    quote.append(String(lines[i].trimmingCharacters(in: .whitespaces).dropFirst()).trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                blocks.append(.quote(quote.joined(separator: "\n")))
                continue
            }

            // List
            if listItem(line) != nil {
                flushParagraph()
                var items: [MarkdownBlock.ListItem] = []
                while i < lines.count {
                    if let item = listItem(lines[i]) {
                        items.append(item)
                    } else if !lines[i].trimmingCharacters(in: .whitespaces).isEmpty, lines[i].hasPrefix("  "), !items.isEmpty {
                        items[items.count - 1].text += " " + lines[i].trimmingCharacters(in: .whitespaces) // continuation
                    } else {
                        break
                    }
                    i += 1
                }
                blocks.append(.list(items: items))
                continue
            }

            paragraph.append(line)
            i += 1
        }
        flushParagraph()
        return blocks
    }

    private static func headingLevel(_ line: String) -> Int? {
        let hashes = line.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return hashes
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.contains("-"), t.contains("|") else { return false }
        return t.allSatisfy { "|-: ".contains($0) }
    }

    private static func cells(_ row: String) -> [String] {
        var r = row
        if r.hasPrefix("|") { r.removeFirst() }
        if r.hasSuffix("|") { r.removeLast() }
        return r.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func listItem(_ line: String) -> MarkdownBlock.ListItem? {
        let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        let body = line.trimmingCharacters(in: .whitespaces)
        let depth = indent / 2
        for bullet in ["- ", "* ", "+ "] where body.hasPrefix(bullet) {
            var text = String(body.dropFirst(2))
            if text.hasPrefix("[ ] ") { text = "☐ " + text.dropFirst(4) }
            if text.hasPrefix("[x] ") || text.hasPrefix("[X] ") { text = "☑ " + text.dropFirst(4) }
            return .init(depth: depth, marker: "•", text: text)
        }
        let digits = body.prefix(while: \.isNumber)
        if !digits.isEmpty, digits.count <= 3 {
            let rest = body.dropFirst(digits.count)
            if rest.hasPrefix(". ") || rest.hasPrefix(") ") {
                return .init(depth: depth, marker: "\(digits).", text: String(rest.dropFirst(2)))
            }
        }
        return nil
    }
}

// MARK: Views

struct MarkdownView: View {
    let text: String
    /// Stable prefix (the message id) so code blocks keep their external window across updates.
    var idPrefix: String = ""

    /// Consecutive text blocks share one selectable text view; code, tables and rules stand alone.
    private enum Segment {
        case text([MarkdownBlock])
        case block(MarkdownBlock, index: Int)
    }

    private static func segments(_ blocks: [MarkdownBlock]) -> [Segment] {
        var out: [Segment] = []
        var run: [MarkdownBlock] = []
        for (index, block) in blocks.enumerated() {
            switch block {
            case .code, .table, .rule:
                if !run.isEmpty { out.append(.text(run)); run = [] }
                out.append(.block(block, index: index))
            default:
                run.append(block)
            }
        }
        if !run.isEmpty { out.append(.text(run)) }
        return out
    }

    var body: some View {
        let segments = Self.segments(MarkdownParser.parse(text))
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                switch segment {
                case .text(let blocks):
                    RichTextView(text: RichTextBuilder.build(blocks))
                case .block(let block, let index):
                    blockView(block, index: index)
                }
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock, index: Int) -> some View {
        switch block {
        case .code(let language, let code, let closed):
            CodeBlockView(language: language, code: code, key: "\(idPrefix)#\(index)", isLive: !closed)
                .textSelection(.enabled)
        case .table(let header, let rows):
            TableView(header: header, rows: rows).textSelection(.enabled)
        case .rule:
            Divider().opacity(0.5)
        default:
            EmptyView()
        }
    }
}

/// Inline Markdown (bold, italic, code, links) via Foundation's parser.
struct InlineText: View {
    let source: String
    init(_ source: String) { self.source = source }

    var body: some View {
        Text(Self.attributed(source))
            .fixedSize(horizontal: false, vertical: true)
    }

    static func attributed(_ source: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard var result = try? AttributedString(markdown: source, options: options) else {
            return AttributedString(source)
        }
        for run in result.runs where run.inlinePresentationIntent?.contains(.code) == true {
            result[run.range].font = .system(size: 12.5, design: .monospaced)
            result[run.range].backgroundColor = Theme.surfaceStrong
        }
        for run in result.runs where run.link != nil {
            result[run.range].foregroundColor = Theme.accent
        }
        return result
    }
}

/// Compact code card: shows a preview (the newest lines while streaming), expands inline,
/// or opens in its own window that keeps updating as code streams in.
struct CodeBlockView: View {
    let language: String
    let code: String
    let key: String
    let isLive: Bool
    @State private var copied = false
    @State private var expanded = false

    static let previewLines = 12

    private var lines: [Substring] { code.split(separator: "\n", omittingEmptySubsequences: false) }
    private var isTruncated: Bool { !expanded && lines.count > Self.previewLines }
    private var shown: String {
        guard isTruncated else { return code }
        let slice = isLive ? lines.suffix(Self.previewLines) : lines.prefix(Self.previewLines)
        return slice.joined(separator: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView(.horizontal, showsIndicators: false) {
                Text(SyntaxHighlighter.attributed(shown, language: language))
                    .font(.system(size: 12.5, design: .monospaced))
                    .lineSpacing(2)
                    .padding(12)
                    .fixedSize(horizontal: true, vertical: true)
            }
            .overlay(alignment: isLive ? .top : .bottom) {
                if isTruncated {
                    LinearGradient(colors: [Theme.codeBackground.opacity(0), Theme.codeBackground],
                                   startPoint: isLive ? .bottom : .top, endPoint: isLive ? .top : .bottom)
                        .frame(height: 28)
                        .allowsHitTesting(false)
                }
            }
            if isTruncated && !isLive {
                Button { expanded = true } label: {
                    Text("Show all \(lines.count) lines")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(Theme.surface)
            }
        }
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.codeBackground))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.hairline))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onChange(of: code) { _, newValue in
            CodeWindowManager.shared.update(key: key, code: newValue, isLive: isLive)
        }
        .onChange(of: isLive) { _, live in
            CodeWindowManager.shared.update(key: key, code: code, isLive: live)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(language.isEmpty ? "code" : language)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text("\(lines.count) line\(lines.count == 1 ? "" : "s")")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .fixedSize()
            if isLive {
                StreamingIndicator(label: nil).scaleEffect(0.7)
            }
            Spacer(minLength: 6)
            // Labels when there's room; icons only in a narrow window (never wrap).
            ViewThatFits(in: .horizontal) {
                actions(showTitles: true)
                actions(showTitles: false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.surface)
    }

    private func actions(showTitles: Bool) -> some View {
        HStack(spacing: showTitles ? 10 : 12) {
            headerButton(copied ? "Copied" : "Copy", icon: copied ? "checkmark" : "doc.on.doc", showTitle: showTitles) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
            }
            if lines.count > Self.previewLines && !isLive {
                headerButton(expanded ? "Collapse" : "Expand", icon: expanded ? "chevron.up" : "chevron.down",
                             showTitle: showTitles) {
                    expanded.toggle()
                }
            }
            headerButton("Open", icon: "arrow.up.right.square", showTitle: showTitles, help: "Open in a separate window") {
                CodeWindowManager.shared.open(key: key, language: language, code: code, isLive: isLive)
            }
        }
        .fixedSize()
    }

    private func headerButton(_ title: String, icon: String, showTitle: Bool, help: String? = nil,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if showTitle {
                    Label(title, systemImage: icon).labelStyle(.titleAndIcon)
                } else {
                    Image(systemName: icon).frame(width: 16, height: 16).contentShape(Rectangle())
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .buttonStyle(.plain)
        .help(help ?? title)
    }
}

struct TableView: View {
    let header: [String]
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(header.indices, id: \.self) { c in
                        cell(header[c]).font(.system(size: 12.5, weight: .semibold))
                    }
                }
                .background(Theme.surfaceStrong)
                ForEach(rows.indices, id: \.self) { r in
                    Divider().opacity(0.4)
                    GridRow {
                        ForEach(header.indices, id: \.self) { c in
                            cell(c < rows[r].count ? rows[r][c] : "").font(.system(size: 12.5))
                        }
                    }
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func cell(_ text: String) -> some View {
        TableCellLayout(maxWidth: 260) {
            InlineText(text)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
        }
    }
}

/// Caps a cell's width and reports the height its text needs once wrapped at that width.
/// `.frame(maxWidth:)` can't: in a horizontal scroll view it reports the one-line height, so rows overlap.
private struct TableCellLayout: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let cell = subviews.first else { return .zero }
        let natural = min(cell.sizeThatFits(.unspecified).width.rounded(.up), maxWidth)
        // Fill the column when it is wider, so the header background has no gaps.
        let width = min(max(proposal.width ?? natural, natural), maxWidth)
        return CGSize(width: width, height: cell.sizeThatFits(.init(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(width: bounds.width, height: nil))
    }
}
