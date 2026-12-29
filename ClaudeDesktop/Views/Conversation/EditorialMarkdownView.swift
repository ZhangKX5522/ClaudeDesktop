import SwiftUI
import AppKit

/// Renders Claude's warm editorial Markdown prose with Anthropic Serif / Noto Serif SC and white-paper code cards.
struct EditorialMarkdownView: View {
    let markdown: String
    let fontStyle: ChatFontStyle

    @Environment(\.colorScheme) private var colorScheme
    private var palette: ClaudePalette { .forScheme(colorScheme) }

    private enum Segment: Identifiable {
        case heading(id: Int, level: Int, text: String)
        case bullet(id: Int, text: String)
        case paragraph(id: Int, text: String)
        case codeBlock(id: Int, lang: String, code: String)

        var id: Int {
            switch self {
            case .heading(let id, _, _): return id
            case .bullet(let id, _): return id
            case .paragraph(let id, _): return id
            case .codeBlock(let id, _, _): return id
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(parseSegments(markdown)) { segment in
                switch segment {
                case .heading(_, let level, let text):
                    Text(inlineAttributed(text, baseSize: level <= 2 ? 20 : 17.5, baseWeight: .medium))
                        .tracking(-0.3)
                        .foregroundStyle(palette.ink)
                        .padding(.top, 6)
                        .textSelection(.enabled)

                case .bullet(_, let text):
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Circle()
                            .fill(palette.primary.opacity(0.85))
                            .frame(width: 4.5, height: 4.5)
                            .offset(y: -2)
                        Text(inlineAttributed(text, baseSize: 15, baseWeight: .regular))
                            .lineSpacing(6)
                            .foregroundStyle(palette.body)
                            .textSelection(.enabled)
                    }

                case .paragraph(_, let text):
                    Text(inlineAttributed(text, baseSize: 15.2, baseWeight: .regular))
                        .lineSpacing(6.5)
                        .foregroundStyle(palette.bodyStrong)
                        .textSelection(.enabled)

                case .codeBlock(_, let lang, let code):
                    fencedCodeCard(languageLabel: lang, code: code)
                }
            }
        }
    }

    private func inlineAttributed(_ raw: String, baseSize: CGFloat, baseWeight: NSFont.Weight) -> AttributedString {
        if var attributed = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            attributed.font = ClaudeFonts.bodyFont(size: baseSize, style: fontStyle, weight: baseWeight)
            for run in attributed.runs {
                if run.inlinePresentationIntent?.contains(.code) == true {
                    attributed[run.range].font = ClaudeFonts.mono(13)
                    attributed[run.range].foregroundColor = Color(hex: "#A84A2E")
                    attributed[run.range].backgroundColor = palette.cardSoft
                } else if run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
                    attributed[run.range].font = ClaudeFonts.bodyFont(size: baseSize, style: fontStyle, weight: .semibold)
                }
            }
            return attributed
        }
        var fallback = AttributedString(raw)
        fallback.font = ClaudeFonts.bodyFont(size: baseSize, style: fontStyle, weight: baseWeight)
        return fallback
    }

    private func fencedCodeCard(languageLabel: String, code: String) -> some View {
        let lines = code.components(separatedBy: .newlines)
        let lang = CodeLanguage.allCases.first { $0.rawValue.lowercased() == languageLabel.lowercased() } ?? .swift

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(languageLabel.isEmpty ? "code" : languageLabel)
                    .font(ClaudeFonts.mono(11))
                    .foregroundStyle(palette.onCodeSoft)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10.5))
                        Text("Copy")
                            .font(ClaudeFonts.sans(11))
                    }
                    .foregroundStyle(palette.onCodeSoft)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(palette.codeSurfaceElevated)
            .overlay(alignment: .bottom) {
                Rectangle().fill(palette.codeBorder).frame(height: 1)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(SyntaxHighlighter.highlightLine(line, language: lang, dark: false))
                            .font(ClaudeFonts.mono(12.5))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(12)
            }
            .background(palette.codeSurface)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.codeBorder, lineWidth: 1)
        )
    }

    private func parseSegments(_ input: String) -> [Segment] {
        let lines = input.components(separatedBy: .newlines)
        var segments: [Segment] = []
        var nextID = 0
        var inCode = false
        var codeLang = ""
        var codeBuffer: [String] = []
        var paragraphBuffer: [String] = []

        func flushParagraph() {
            let joined = paragraphBuffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                segments.append(.paragraph(id: nextID, text: joined))
                nextID += 1
            }
            paragraphBuffer.removeAll()
        }

        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                if inCode {
                    segments.append(.codeBlock(id: nextID, lang: codeLang, code: codeBuffer.joined(separator: "\n")))
                    nextID += 1
                    inCode = false
                    codeLang = ""
                    codeBuffer.removeAll()
                } else {
                    flushParagraph()
                    inCode = true
                    codeLang = String(line.trimmingCharacters(in: .whitespaces).dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
                continue
            }

            if inCode {
                codeBuffer.append(line)
                continue
            }

            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                flushParagraph()
            } else if trimmed.hasPrefix("### ") {
                flushParagraph()
                segments.append(.heading(id: nextID, level: 3, text: String(trimmed.dropFirst(4))))
                nextID += 1
            } else if trimmed.hasPrefix("## ") {
                flushParagraph()
                segments.append(.heading(id: nextID, level: 2, text: String(trimmed.dropFirst(3))))
                nextID += 1
            } else if trimmed.hasPrefix("# ") {
                flushParagraph()
                segments.append(.heading(id: nextID, level: 1, text: String(trimmed.dropFirst(2))))
                nextID += 1
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flushParagraph()
                segments.append(.bullet(id: nextID, text: String(trimmed.dropFirst(2))))
                nextID += 1
            } else {
                paragraphBuffer.append(line)
            }
        }

        if inCode && !codeBuffer.isEmpty {
            segments.append(.codeBlock(id: nextID, lang: codeLang, code: codeBuffer.joined(separator: "\n")))
        } else {
            flushParagraph()
        }

        return segments
    }
}
