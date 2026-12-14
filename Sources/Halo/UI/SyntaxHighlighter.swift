import AppKit
import SwiftUI

/// Small regex-based highlighter: comments, strings, keywords, numbers, types, calls, and HTML tags.
/// Not a full parser; it's tuned to look right for common languages while staying fast enough
/// to re-run on every streaming update.
enum SyntaxHighlighter {
    enum Token { case keyword, string, comment, number, type, function, tag, attribute }

    struct Palette {
        let plain: NSColor
        let colors: [Token: NSColor]

        static let dark = Palette(plain: NSColor(white: 0.9, alpha: 1), colors: [
            .keyword: hex(0xC792EA), .string: hex(0xC3E88D), .comment: hex(0x7F848E),
            .number: hex(0xF78C6C), .type: hex(0xFFCB6B), .function: hex(0x82AAFF),
            .tag: hex(0xF07178), .attribute: hex(0xFFCB6B),
        ])
        static let light = Palette(plain: NSColor(white: 0.12, alpha: 1), colors: [
            .keyword: hex(0x9B2393), .string: hex(0xC41A16), .comment: hex(0x6C7986),
            .number: hex(0x1C00CF), .type: hex(0x0B4F79), .function: hex(0x326D74),
            .tag: hex(0x881280), .attribute: hex(0x994500),
        ])

        /// Follows light/dark appearance.
        static func color(_ token: Token) -> NSColor {
            NSColor(name: nil) { appearance in
                let palette = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                return palette.colors[token] ?? palette.plain
            }
        }
    }

    private enum Family { case cLike, hash, markup, css, sql, json, plain }

    private static func family(_ language: String) -> Family {
        switch language.lowercased() {
        case "swift", "js", "javascript", "jsx", "ts", "typescript", "tsx", "java", "kotlin", "kt", "c", "cpp", "c++",
             "h", "hpp", "cs", "csharp", "go", "golang", "rust", "rs", "dart", "php", "scala", "objc", "objective-c":
            return .cLike
        case "python", "py", "ruby", "rb", "bash", "sh", "shell", "zsh", "console", "yaml", "yml", "toml", "r",
             "perl", "dockerfile", "makefile", "ini", "conf":
            return .hash
        case "html", "xml", "svg", "vue", "svelte", "xhtml", "plist":
            return .markup
        case "css", "scss", "sass", "less":
            return .css
        case "sql", "postgres", "postgresql", "mysql", "sqlite":
            return .sql
        case "json", "jsonc", "json5":
            return .json
        case "":
            return .cLike // unlabeled blocks are usually code; c-like rules are a safe default
        default:
            return .plain
        }
    }

    private static let keywords: Set<String> = [
        // C-like / JS / Swift / Go / Rust / Java
        "func", "function", "let", "var", "const", "if", "else", "for", "while", "do", "return", "switch", "case",
        "default", "break", "continue", "class", "struct", "enum", "protocol", "interface", "extends", "implements",
        "import", "export", "from", "as", "new", "this", "self", "super", "try", "catch", "finally", "throw", "throws",
        "async", "await", "static", "public", "private", "protected", "internal", "fileprivate", "final", "override",
        "init", "deinit", "extension", "guard", "in", "of", "typeof", "instanceof", "void", "null", "nil", "true",
        "false", "undefined", "package", "type", "where", "fn", "impl", "pub", "mut", "use", "mod", "match", "trait",
        "go", "defer", "chan", "select", "map", "range", "yield", "lazy", "weak", "inout", "some", "any", "is",
        "int", "float", "double", "char", "bool", "string", "long", "short", "unsigned", "auto", "virtual",
        "namespace", "using", "template", "typename", "operator", "delete", "sizeof", "readonly", "abstract",
        // Python / Ruby / shell
        "def", "elif", "lambda", "pass", "with", "None", "True", "False", "and", "or", "not", "global", "nonlocal",
        "raise", "except", "assert", "del", "end", "elsif", "unless", "module", "require", "then", "fi", "done",
        "esac", "echo", "export", "local", "source",
    ]

    private static let sqlKeywords: Set<String> = [
        "select", "from", "where", "join", "left", "right", "inner", "outer", "on", "group", "by", "order", "having",
        "insert", "into", "values", "update", "set", "delete", "create", "table", "alter", "drop", "index", "and",
        "or", "not", "null", "is", "as", "distinct", "limit", "offset", "union", "all", "case", "when", "then",
        "else", "end", "primary", "key", "foreign", "references", "default", "with", "returning", "count", "sum",
        "avg", "min", "max", "exists", "in", "like", "between", "desc", "asc", "true", "false",
    ]

    private static func regex(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static let blockComment = regex(#"/\*[\s\S]*?(\*/|$)"#)
    private static let lineComment = regex(#"//[^\n]*"#)
    private static let hashComment = regex(#"(?m)(^|\s)#[^\n]*"#)
    private static let sqlComment = regex(#"--[^\n]*"#)
    private static let htmlComment = regex(#"<!--[\s\S]*?(-->|$)"#)
    private static let strings = regex(#""(?:\\.|[^"\\\n])*"?|'(?:\\.|[^'\\\n])*'?|`(?:\\.|[^`\\])*`?"#)
    private static let numbers = regex(#"\b(0x[0-9a-fA-F]+|\d+(\.\d+)?([eE][+-]?\d+)?)\b"#)
    private static let words = regex(#"\b[A-Za-z_][A-Za-z0-9_]*\b"#)
    private static let calls = regex(#"\b([a-z_][A-Za-z0-9_]*)(?=\s*\()"#)
    private static let types = regex(#"\b[A-Z][A-Za-z0-9_]*\b"#)
    private static let tags = regex(#"</?[A-Za-z][\w:-]*|/?>"#)
    private static let attributes = regex(#"\s([A-Za-z_:][\w:.-]*)(?=\s*=)"#)
    private static let cssProperty = regex(#"(?m)([a-z-]+)(?=\s*:[^:])"#)
    private static let jsonKey = regex(#""(?:\\.|[^"\\])*"(?=\s*:)"#)

    /// Token ranges, non-overlapping, earlier rules win.
    static func tokens(in code: String, language: String) -> [(NSRange, Token)] {
        let ns = code as NSString
        let full = NSRange(location: 0, length: ns.length)
        var claimed = IndexSet()
        var result: [(NSRange, Token)] = []

        func apply(_ re: NSRegularExpression, _ token: Token, group: Int = 0, filter: ((String) -> Bool)? = nil) {
            for match in re.matches(in: code, range: full) {
                let range = match.range(at: group)
                guard range.location != NSNotFound, range.length > 0,
                      !claimed.intersects(integersIn: range.location..<(range.location + range.length)) else { continue }
                if let filter, !filter(ns.substring(with: range)) { continue }
                claimed.insert(integersIn: range.location..<(range.location + range.length))
                result.append((range, token))
            }
        }

        switch family(language) {
        case .cLike:
            apply(blockComment, .comment); apply(lineComment, .comment); apply(strings, .string)
            apply(words, .keyword) { keywords.contains($0) }
            apply(numbers, .number); apply(types, .type); apply(calls, .function, group: 1)
        case .hash:
            apply(strings, .string); apply(hashComment, .comment)
            apply(words, .keyword) { keywords.contains($0) }
            apply(numbers, .number); apply(calls, .function, group: 1)
        case .markup:
            // HTML often embeds JS/CSS; layer C-like rules under the markup ones.
            apply(htmlComment, .comment); apply(blockComment, .comment)
            apply(lineComment, .comment) { !$0.hasPrefix("//>") }
            apply(strings, .string); apply(tags, .tag); apply(attributes, .attribute, group: 1)
            apply(words, .keyword) { keywords.contains($0) }
            apply(numbers, .number); apply(calls, .function, group: 1)
        case .css:
            apply(blockComment, .comment); apply(strings, .string)
            apply(cssProperty, .attribute, group: 1); apply(numbers, .number)
        case .sql:
            apply(sqlComment, .comment); apply(strings, .string)
            apply(words, .keyword) { sqlKeywords.contains($0.lowercased()) }
            apply(numbers, .number)
        case .json:
            apply(jsonKey, .attribute); apply(strings, .string); apply(numbers, .number)
            apply(words, .keyword) { ["true", "false", "null"].contains($0) }
        case .plain:
            break
        }
        return result
    }

    /// For the external code window (NSTextView).
    static func attributed(_ code: String, language: String, font: NSFont, paragraph: NSParagraphStyle,
                           palette: Palette = .dark) -> NSAttributedString {
        let out = NSMutableAttributedString(string: code, attributes: [
            .font: font, .foregroundColor: palette.plain, .paragraphStyle: paragraph,
        ])
        for (range, token) in tokens(in: code, language: language) {
            out.addAttribute(.foregroundColor, value: palette.colors[token] ?? palette.plain, range: range)
        }
        return out
    }

    /// For in-chat code cards (SwiftUI Text); colours follow the app's light/dark theme.
    static func attributed(_ code: String, language: String) -> AttributedString {
        var out = AttributedString(code)
        for (range, token) in tokens(in: code, language: language) {
            guard let r = Range(range, in: code),
                  let lower = AttributedString.Index(r.lowerBound, within: out),
                  let upper = AttributedString.Index(r.upperBound, within: out) else { continue }
            out[lower..<upper].foregroundColor = Color(nsColor: Palette.color(token))
        }
        return out
    }

    private static func hex(_ value: Int) -> NSColor {
        NSColor(red: CGFloat((value >> 16) & 0xFF) / 255,
                green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
