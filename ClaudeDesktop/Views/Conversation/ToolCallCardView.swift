import SwiftUI
import AppKit

/// Warm light-paper Claude tool call card (white code surface, alabaster chrome, hairline borders).
struct ToolCallCardView: View {
    let block: ToolCallBlock
    let onToggleExpand: () -> Void
    let onOpenInInspector: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    private var palette: ClaudePalette { .forScheme(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Warm Light Header Bar
            HStack(spacing: 8) {
                Button(action: onToggleExpand) {
                    HStack(spacing: 8) {
                        statusIndicator

                        Text(block.kind.badgeLabel)
                            .font(ClaudeFonts.mono(11, weight: .semibold))
                            .foregroundStyle(badgeForeground)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(badgeBackground, in: RoundedRectangle(cornerRadius: 5, style: .continuous))

                        Text(block.title)
                            .font(ClaudeFonts.mono(12))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)

                        if !block.subtitle.isEmpty {
                            Text(block.subtitle)
                                .font(ClaudeFonts.sans(11.5))
                                .foregroundStyle(palette.muted)
                                .lineLimit(1)
                        }

                        if block.additions > 0 || block.deletions > 0 {
                            HStack(spacing: 4) {
                                if block.additions > 0 {
                                    Text("+\(block.additions)")
                                        .foregroundStyle(palette.success)
                                }
                                if block.deletions > 0 {
                                    Text("-\(block.deletions)")
                                        .foregroundStyle(palette.error)
                                }
                            }
                            .font(ClaudeFonts.mono(11))
                        }

                        Spacer(minLength: 4)

                        Image(systemName: block.isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.mutedSoft)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if block.filePath != nil || block.diffFile != nil {
                    Button(action: onOpenInInspector) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.muted)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("在右侧面板打开")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(palette.codeSurfaceElevated)

            // Expanded Light Paper Body
            if block.isExpanded {
                Rectangle()
                    .fill(palette.codeBorder)
                    .frame(height: 1)

                expandedBody
            }
        }
        .background(palette.codeSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.codeBorder, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if block.status == .running {
            ProgressView()
                .controlSize(.mini)
                .tint(palette.primary)
                .frame(width: 14, height: 14)
        } else {
            Image(systemName: block.kind.sfSymbol)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.muted)
                .frame(width: 14, height: 14)
        }
    }

    private var badgeForeground: Color {
        switch block.kind {
        case .editDiff, .editBuffer: return palette.primary
        case .gitStatus, .gitLog: return palette.accentTeal
        default: return palette.bodyStrong
        }
    }

    private var badgeBackground: Color {
        switch block.kind {
        case .editDiff, .editBuffer: return palette.primarySoft
        case .gitStatus, .gitLog: return palette.accentTeal.opacity(0.12)
        default: return palette.cardBg
        }
    }

    @ViewBuilder
    private var expandedBody: some View {
        if let diff = block.diffFile {
            diffBody(diff)
        } else if !block.codeLines.isEmpty {
            codeBody(
                lines: block.codeLines,
                language: block.language ?? .swift,
                isEditPreview: block.kind == .editBuffer
            )
        } else if !block.plainLines.isEmpty {
            plainOutputBody(lines: block.plainLines)
        }
    }

    private func codeBody(lines: [CodeDisplayLine], language: CodeLanguage, isEditPreview: Bool) -> some View {
        let visibleCount = block.status == .running
            ? min(lines.count, max(1, block.streamedLineCount))
            : lines.count
        let visibleLines = Array(lines.prefix(min(visibleCount, 26)))

        return VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(visibleLines.enumerated()), id: \.element.id) { idx, line in
                        let isLiveCursor = block.status == .running && idx == visibleLines.count - 1
                        HStack(alignment: .top, spacing: 0) {
                            Text("\(line.lineNumber)")
                                .font(ClaudeFonts.mono(11))
                                .foregroundStyle(palette.mutedSoft)
                                .frame(width: 40, alignment: .trailing)
                                .padding(.trailing, 10)

                            if isEditPreview {
                                Text("│")
                                    .font(ClaudeFonts.mono(11.5))
                                    .foregroundStyle(palette.primary.opacity(0.75))
                                    .padding(.trailing, 6)
                            }

                            Text(SyntaxHighlighter.highlightLine(line.text, language: language, dark: false))
                                .font(ClaudeFonts.mono(12))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: true, vertical: false)

                            Spacer(minLength: 16)
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 8)
                        .background(
                            isLiveCursor
                                ? palette.activeLineHighlight
                                : (isEditPreview ? palette.primary.opacity(0.035) : Color.clear)
                        )
                    }
                }
                .padding(.vertical, 8)
            }

            if lines.count > 26 && block.status == .completed {
                HStack {
                    Text("已展示前 26 / \(lines.count) 行 · 点击右上角 ↗ 在代码面板查看完整文件")
                        .font(ClaudeFonts.sans(11))
                        .foregroundStyle(palette.muted)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(palette.codeSurfaceElevated)
                .overlay(alignment: .top) {
                    Rectangle().fill(palette.codeBorder).frame(height: 1)
                }
            }
        }
        .background(palette.codeSurface)
    }

    private func diffBody(_ diff: GitDiffFile) -> some View {
        let allLines = diff.hunks.flatMap { $0.lines }
        let visibleCount = block.status == .running
            ? min(allLines.count, max(1, block.streamedLineCount))
            : min(allLines.count, 34)
        let visibleLines = Array(allLines.prefix(visibleCount))
        let lang = block.language ?? .swift

        return VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(visibleLines) { line in
                        HStack(alignment: .top, spacing: 0) {
                            Text(line.oldLineNumber.map(String.init) ?? "")
                                .font(ClaudeFonts.mono(10.5))
                                .foregroundStyle(palette.mutedSoft.opacity(0.8))
                                .frame(width: 34, alignment: .trailing)

                            Text(line.newLineNumber.map(String.init) ?? "")
                                .font(ClaudeFonts.mono(10.5))
                                .foregroundStyle(palette.mutedSoft.opacity(0.8))
                                .frame(width: 34, alignment: .trailing)
                                .padding(.trailing, 8)

                            Text(diffMarker(for: line.kind))
                                .font(ClaudeFonts.mono(12, weight: .semibold))
                                .foregroundStyle(diffMarkerColor(for: line.kind))
                                .frame(width: 14, alignment: .center)

                            if line.kind == .hunkHeader || line.kind == .meta {
                                Text(line.text)
                                    .font(ClaudeFonts.mono(11.5))
                                    .foregroundStyle(palette.diffHunkText)
                                    .fixedSize(horizontal: true, vertical: false)
                            } else {
                                Text(SyntaxHighlighter.highlightLine(line.text, language: lang, dark: false))
                                    .font(ClaudeFonts.mono(12))
                                    .fixedSize(horizontal: true, vertical: false)
                            }

                            Spacer(minLength: 16)
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 6)
                        .background(diffRowBackground(for: line.kind))
                    }
                }
                .padding(.vertical, 6)
            }

            if let source = block.diffSourceLabel {
                HStack {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.accentTeal)
                    Text("Git Diff · \(source)")
                        .font(ClaudeFonts.sans(11))
                        .foregroundStyle(palette.muted)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(palette.codeSurfaceElevated)
                .overlay(alignment: .top) {
                    Rectangle().fill(palette.codeBorder).frame(height: 1)
                }
            }
        }
        .background(palette.codeSurface)
    }

    private func plainOutputBody(lines: [String]) -> some View {
        let visibleCount = block.status == .running
            ? min(lines.count, max(1, block.streamedLineCount))
            : lines.count
        let visibleLines = Array(lines.prefix(visibleCount))

        return ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 3.5) {
                ForEach(Array(visibleLines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(ClaudeFonts.mono(11.5))
                        .foregroundStyle(palette.bodyStrong)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(palette.codeSurfaceSoft)
    }

    private func diffMarker(for kind: GitDiffLineKind) -> String {
        switch kind {
        case .addition: return "+"
        case .deletion: return "-"
        case .hunkHeader: return "@"
        case .context, .meta: return " "
        }
    }

    private func diffMarkerColor(for kind: GitDiffLineKind) -> Color {
        switch kind {
        case .addition: return palette.diffAddText
        case .deletion: return palette.diffDelText
        case .hunkHeader: return palette.diffHunkText
        case .context, .meta: return palette.mutedSoft
        }
    }

    private func diffRowBackground(for kind: GitDiffLineKind) -> Color {
        switch kind {
        case .addition: return palette.diffAddBg
        case .deletion: return palette.diffDelBg
        case .hunkHeader: return palette.diffHunkBg
        case .context, .meta: return .clear
        }
    }
}
