import SwiftUI
import AppKit

/// Fast, deterministic syntax highlighter styled with Claude's warm dark/light editorial palette.
enum SyntaxHighlighter {
    struct Palette {
        let plain: NSColor
        let keyword: NSColor
        let typeName: NSColor
        let string: NSColor
        let comment: NSColor
        let number: NSColor
        let attribute: NSColor
        let functionCall: NSColor

        static let claudeDark = Palette(
            plain: NSColor(hex: "#EDEAE2"),
            keyword: NSColor(hex: "#E08B6F"),     // Warm Claude coral
            typeName: NSColor(hex: "#E8B973"),    // Warm amber gold
            string: NSColor(hex: "#8BC99B"),      // Soft sage green
            comment: NSColor(hex: "#7F7C74"),     // Muted warm slate
            number: NSColor(hex: "#7CC6C3"),      // Soft Anthropic teal
            attribute: NSColor(hex: "#D595B8"),   // Muted plum
            functionCall: NSColor(hex: "#9BBCE0") // Editorial soft sky
        )

        static let claudeLight = Palette(
            plain: NSColor(hex: "#252523"),
            keyword: NSColor(hex: "#B55538"),     // Deep terracotta coral
            typeName: NSColor(hex: "#9B6A1A"),    // Warm ochre
            string: NSColor(hex: "#2D7A4D"),      // Forest green
            comment: NSColor(hex: "#8E8B82"),     // Warm muted gray
            number: NSColor(hex: "#287C78"),      // Deep teal
            attribute: NSColor(hex: "#8C4A6E"),   // Plum
            functionCall: NSColor(hex: "#326496") // Slate blue
        )
    }

    private static let sharedKeywords: Set<String> = [
        "import", "export", "from", "as", "return", "if", "else", "for", "while", "do",
        "switch", "case", "default", "break", "continue", "guard", "defer", "throw", "throws",
        "try", "catch", "finally", "async", "await", "yield", "in", "of", "is", "where",
        "let", "var", "const", "static", "final", "public", "private", "fileprivate",
        "internal", "open", "protected", "override", "mutating", "weak", "unowned",
        "struct", "class", "enum", "protocol", "actor", "extension", "func", "function",
        "def", "fn", "trait", "impl", "interface", "type", "typealias", "package", "module",
        "namespace", "using", "include", "init", "deinit", "self", "Self", "super", "this",
        "true", "false", "nil", "null", "undefined", "None", "True", "False", "some", "any",
        "new", "delete", "sizeof", "typeof", "void", "pub", "mod", "use", "match", "ref",
        "select", "from", "join", "on", "group", "order", "by", "limit", "insert", "update"
    ]

    private static let tokenRegex: NSRegularExpression = {
        let pattern = [
            #"//[^\n]*"#,                               // line comment //
            #"#[^\n]*"#,                                // hash comment / directive
            #"/\*[\s\S]*?\*/"#,                         // block comment
            #""(?:\\.|[^"\\])*""#,                      // double quoted string
            #"'(?:\\.|[^'\\])*'"#,                      // single quoted string
            #"`(?:\\.|[^`\\])*`"#,                      // template string
            #"@[A-Za-z_][A-Za-z0-9_]*"#,                // attribute / decorator
            #"\b0x[0-9A-Fa-f_]+\b|\b\d+(?:\.\d+)?\b"#,  // number
            #"\b[A-Za-z_][A-Za-z0-9_]*\b(?=\s*\()"#,    // function call
            #"\b[A-Za-z_][A-Za-z0-9_]*\b"#              // identifier / keyword / type
        ].joined(separator: "|")
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    static func highlightLine(
        _ line: String,
        language: CodeLanguage,
        dark: Bool = true
    ) -> AttributedString {
        let palette = dark ? Palette.claudeDark : Palette.claudeLight
        let attr = NSMutableAttributedString(
            string: line,
            attributes: [.foregroundColor: palette.plain]
        )

        guard !line.isEmpty, line.count <= 2000 else {
            return AttributedString(attr)
        }

        let nsLine = line as NSString
        let fullRange = NSRange(location: 0, length: nsLine.length)

        let matches = tokenRegex.matches(in: line, options: [], range: fullRange)
        for match in matches {
            let range = match.range
            let token = nsLine.substring(with: range)

            if token.hasPrefix("//") || token.hasPrefix("/*") {
                attr.addAttribute(.foregroundColor, value: palette.comment, range: range)
            } else if token.hasPrefix("#") {
                if language == .python || language == .ruby || language == .shell || language == .yaml || language == .toml || language == .dockerfile || language == .makefile {
                    attr.addAttribute(.foregroundColor, value: palette.comment, range: range)
                } else {
                    attr.addAttribute(.foregroundColor, value: palette.attribute, range: range)
                }
            } else if token.hasPrefix("\"") || token.hasPrefix("'") || token.hasPrefix("`") {
                attr.addAttribute(.foregroundColor, value: palette.string, range: range)
            } else if token.hasPrefix("@") {
                attr.addAttribute(.foregroundColor, value: palette.attribute, range: range)
            } else if let first = token.first, first.isNumber {
                attr.addAttribute(.foregroundColor, value: palette.number, range: range)
            } else if sharedKeywords.contains(token) {
                attr.addAttribute(.foregroundColor, value: palette.keyword, range: range)
            } else if let first = token.first, first.isUppercase {
                attr.addAttribute(.foregroundColor, value: palette.typeName, range: range)
            } else {
                // Check if immediately followed by '(' for function call styling
                let endLoc = range.location + range.length
                if endLoc < nsLine.length {
                    let nextChar = nsLine.substring(with: NSRange(location: endLoc, length: 1))
                    if nextChar == "(" {
                        attr.addAttribute(.foregroundColor, value: palette.functionCall, range: range)
                    }
                }
            }
        }

        return AttributedString(attr)
    }
}

extension NSColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: CGFloat
        switch cleaned.count {
        case 6:
            r = CGFloat((int >> 16) & 0xFF) / 255.0
            g = CGFloat((int >> 8) & 0xFF) / 255.0
            b = CGFloat(int & 0xFF) / 255.0
        default:
            r = 0.5; g = 0.5; b = 0.5
        }
        self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}
