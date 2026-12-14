import AppKit
import SwiftUI

/// Builds one NSAttributedString from a run of text blocks (headings, paragraphs, lists, quotes),
/// so a single drag can select across all of them. SwiftUI's `.textSelection` stops at each Text.
enum RichTextBuilder {
    static let quoteKey = NSAttributedString.Key("HaloQuote")
    static let bodySize: CGFloat = 13.5

    static func build(_ blocks: [MarkdownBlock]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for (index, block) in blocks.enumerated() {
            let isLast = index == blocks.count - 1
            switch block {
            case .heading(let level, let text):
                let size: CGFloat = [0, 18, 16, 14.5, 13.5, 13.5, 13.5][level]
                let style = paragraph(spacingBefore: level <= 2 ? 6 : 3, spacingAfter: 4, lineSpacing: 2)
                out.append(inline(text, size: size, weight: .semibold, style: style))
            case .paragraph(let text):
                out.append(inline(text, size: bodySize, style: paragraph(spacingAfter: 10, lineSpacing: 3)))
            case .list(let items):
                for (i, item) in items.enumerated() {
                    let indent = CGFloat(item.depth) * 16
                    let markerWidth: CGFloat = item.marker == "•" ? 14 : 20
                    let style = paragraph(spacingAfter: i == items.count - 1 ? 10 : 5, lineSpacing: 3)
                    style.firstLineHeadIndent = indent
                    style.headIndent = indent + markerWidth
                    style.tabStops = [NSTextTab(textAlignment: .left, location: indent + markerWidth)]
                    let line = NSMutableAttributedString(string: item.marker + "\t", attributes: [
                        .font: NSFont.systemFont(ofSize: bodySize),
                        .foregroundColor: NSColor.secondaryLabelColor,
                        .paragraphStyle: style,
                    ])
                    line.append(inline(item.text, size: bodySize, style: style))
                    if i < items.count - 1 { line.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: style])) }
                    out.append(line)
                }
            case .quote(let text):
                let style = paragraph(spacingAfter: 10, lineSpacing: 3)
                style.firstLineHeadIndent = 12
                style.headIndent = 12
                let quote = NSMutableAttributedString(attributedString: inline(text, size: bodySize, style: style,
                                                                               color: .secondaryLabelColor))
                quote.addAttribute(quoteKey, value: true, range: NSRange(location: 0, length: quote.length))
                out.append(quote)
            case .code, .table, .rule:
                continue // rendered as their own views
            }
            if !isLast { out.append(NSAttributedString(string: "\n")) }
        }
        // No spacing below the final paragraph; the surrounding stack spaces blocks.
        let last = (out.string as NSString).paragraphRange(for: NSRange(location: max(out.length - 1, 0), length: 0))
        out.enumerateAttribute(.paragraphStyle, in: last) { value, range, _ in
            guard let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle else { return }
            style.paragraphSpacing = 0
            out.addAttribute(.paragraphStyle, value: style, range: range)
        }
        return out
    }

    private static func paragraph(spacingBefore: CGFloat = 0, spacingAfter: CGFloat, lineSpacing: CGFloat) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacingBefore = spacingBefore
        style.paragraphSpacing = spacingAfter
        style.lineSpacing = lineSpacing
        return style
    }

    /// Inline Markdown (bold, italic, code, links, strikethrough) → AppKit attributes.
    private static func inline(_ source: String, size: CGFloat, weight: NSFont.Weight = .regular,
                               style: NSParagraphStyle, color: NSColor = .labelColor) -> NSAttributedString {
        // Line breaks inside a block stay in one paragraph, so paragraph spacing only falls between blocks.
        let source = source.replacingOccurrences(of: "\n", with: "\u{2028}")
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let parsed = (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
        let out = NSMutableAttributedString()
        for run in parsed.runs {
            let text = String(parsed[run.range].characters)
            let intent = run.inlinePresentationIntent ?? []
            var font: NSFont
            if intent.contains(.code) {
                font = .monospacedSystemFont(ofSize: size - 1, weight: weight)
            } else {
                font = .systemFont(ofSize: size, weight: intent.contains(.stronglyEmphasized) ? .semibold : weight)
            }
            if intent.contains(.emphasized) {
                font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
            }
            var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
            if intent.contains(.code) { attrs[.backgroundColor] = Theme.surfaceStrongNSColor }
            if intent.contains(.strikethrough) { attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if let link = run.link { attrs[.link] = link }
            out.append(NSAttributedString(string: text, attributes: attrs))
        }
        return out
    }
}

/// Read-only, selectable text that sizes itself to its content (height for the given width).
struct RichTextView: NSViewRepresentable {
    let text: NSAttributedString

    func makeNSView(context: Context) -> QuoteTextView {
        let tv = QuoteTextView(frame: .zero)
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.isRichText = true
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.isVerticallyResizable = false
        tv.isHorizontallyResizable = false
        tv.linkTextAttributes = [.foregroundColor: Theme.accentNSColor, .cursor: NSCursor.pointingHand]
        tv.selectedTextAttributes = [.backgroundColor: NSColor.selectedTextBackgroundColor]
        tv.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tv.textStorage?.setAttributedString(text)
        return tv
    }

    func updateNSView(_ tv: QuoteTextView, context: Context) {
        guard let storage = tv.textStorage, !storage.isEqual(to: text) else { return }
        storage.setAttributedString(text)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView tv: QuoteTextView, context: Context) -> CGSize? {
        guard let container = tv.textContainer, let layout = tv.layoutManager else { return nil }
        let width = max(proposal.width ?? 320, 10)
        if container.size.width != width {
            container.size = NSSize(width: width, height: .greatestFiniteMagnitude)
        }
        layout.ensureLayout(for: container)
        return CGSize(width: width, height: ceil(layout.usedRect(for: container).height))
    }
}

/// Draws the bar beside quoted text.
final class QuoteTextView: NSTextView {
    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let storage = textStorage, let layout = layoutManager, let container = textContainer else { return }
        storage.enumerateAttribute(RichTextBuilder.quoteKey, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard value != nil else { return }
            let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let bounds = layout.boundingRect(forGlyphRange: glyphs, in: container)
            Theme.accentNSColor.withAlphaComponent(0.6).setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: bounds.minY, width: 2, height: bounds.height), xRadius: 1, yRadius: 1).fill()
        }
    }
}
