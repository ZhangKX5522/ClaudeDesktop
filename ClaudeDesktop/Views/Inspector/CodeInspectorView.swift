import SwiftUI
import AppKit

/// Warm white-paper Claude code viewer (crisp `#FFFFFF` code surface, `#F5F2EB` header/footer, `#E6DFD8` hairlines).
struct CodeInspectorView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedFeedback = false
    @State private var isSymbolsPopoverOpen = false

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    var body: some View {
        if let file = model.activeCodeFile {
            VStack(spacing: 0) {
                // Warm Light Editorial Code Header
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color(hex: file.language.badgeHex))
                        .frame(width: 8, height: 8)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(file.fileName)
                            .font(ClaudeFonts.mono(12, weight: .semibold))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                        Text(file.relativePath)
                            .font(ClaudeFonts.mono(10.5))
                            .foregroundStyle(palette.muted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 4)

                    if !file.symbols.isEmpty {
                        Button {
                            isSymbolsPopoverOpen.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "list.bullet.indent")
                                    .font(.system(size: 10.5))
                                Text("\(file.symbols.count)")
                                    .font(ClaudeFonts.mono(10.5))
                            }
                            .foregroundStyle(palette.bodyStrong)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(palette.codeSurface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(palette.codeBorder, lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                        .help("跳转到 \(file.fileName) 中的符号")
                        .popover(isPresented: $isSymbolsPopoverOpen, arrowEdge: .bottom) {
                            ScrollView {
                                LazyVStack(alignment: .leading, spacing: 2) {
                                    ForEach(file.symbols.prefix(60)) { sym in
                                        Button {
                                            model.openCodeFile(file, highlightRange: sym.lineNumber...sym.endLineNumber)
                                            isSymbolsPopoverOpen = false
                                        } label: {
                                            HStack(spacing: 8) {
                                                Text(sym.kind.badge)
                                                    .font(ClaudeFonts.mono(10.5, weight: .semibold))
                                                    .foregroundStyle(palette.primary)
                                                    .frame(width: 18, height: 18)
                                                    .background(palette.primarySoft, in: RoundedRectangle(cornerRadius: 4))
                                                Text(sym.name)
                                                    .font(ClaudeFonts.mono(12))
                                                    .foregroundStyle(palette.ink)
                                                    .lineLimit(1)
                                                Spacer()
                                                Text("L\(sym.lineNumber)")
                                                    .font(ClaudeFonts.mono(10.5))
                                                    .foregroundStyle(palette.muted)
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 5)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(8)
                            }
                            .frame(width: 260, height: min(320, CGFloat(file.symbols.count) * 32 + 20))
                            .background(palette.canvas)
                        }
                    }

                    Button {
                        model.askClaudeToAnalyze(file: file)
                    } label: {
                        HStack(spacing: 5) {
                            ClaudeStarburstView(size: 11.5, color: palette.primary)
                            Text("Analyze")
                                .font(ClaudeFonts.sans(11.5, weight: .medium))
                        }
                        .foregroundStyle(palette.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.primarySoft, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(palette.primary.opacity(0.32), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("让 Claude 分析此真实代码文件")

                    Button {
                        let content = model.activeCodeLines.map(\.text).joined(separator: "\n")
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(content, forType: .string)
                        copiedFeedback = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                            copiedFeedback = false
                        }
                    } label: {
                        Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11))
                            .foregroundStyle(copiedFeedback ? palette.success : palette.muted)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .help("复制源码")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(palette.codeSurfaceElevated)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(palette.codeBorder).frame(height: 1)
                }

                // Live Active Reading / Editing Banner
                if isCurrentFileActiveInSimulation(file) {
                    HStack(spacing: 8) {
                        ClaudeStarburstView(size: 12.5, color: palette.primary, isAnimating: false)
                        Text(activeBannerLabel)
                            .font(ClaudeFonts.mono(11))
                            .foregroundStyle(palette.bodyStrong)
                            .lineLimit(1)
                        Spacer()
                        Text("LIVE")
                            .font(ClaudeFonts.mono(9.5, weight: .semibold))
                            .foregroundStyle(palette.primary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(palette.primarySoft, in: Capsule())
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(palette.primary.opacity(0.06))
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(palette.primary.opacity(0.22)).frame(height: 1)
                    }
                }

                // Syntax-Highlighted Real Code Listing on Clean White Paper
                ScrollViewReader { proxy in
                    ScrollView([.vertical, .horizontal]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(model.activeCodeLines) { line in
                                let isHighlighted = model.activeHighlightedRange?.contains(line.lineNumber) ?? false
                                HStack(alignment: .top, spacing: 0) {
                                    Rectangle()
                                        .fill(isHighlighted ? palette.primary : .clear)
                                        .frame(width: 2.5)

                                    Text("\(line.lineNumber)")
                                        .font(ClaudeFonts.mono(11))
                                        .foregroundStyle(isHighlighted ? palette.primary : palette.mutedSoft)
                                        .frame(width: 44, alignment: .trailing)
                                        .padding(.trailing, 12)
                                        .background(isHighlighted ? Color.clear : palette.codeGutterBg)

                                    Text(SyntaxHighlighter.highlightLine(line.text, language: file.language, dark: false))
                                        .font(ClaudeFonts.mono(12.2))
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: true, vertical: false)

                                    Spacer(minLength: 24)
                                }
                                .padding(.vertical, 2)
                                .background(isHighlighted ? palette.activeLineHighlight : Color.clear)
                                .id(line.lineNumber)
                            }
                        }
                        .padding(.vertical, 10)
                    }
                    .background(palette.codeSurface)
                    .onChange(of: model.activeHighlightedRange) { _, newRange in
                        if let target = newRange?.lowerBound {
                            withAnimation(.easeInOut(duration: 0.28)) {
                                proxy.scrollTo(max(1, target - 3), anchor: .top)
                            }
                        }
                    }
                }

                // Warm Light Status Footer Bar
                HStack(spacing: 12) {
                    Text(file.language.rawValue)
                        .font(ClaudeFonts.mono(10.5, weight: .medium))
                        .foregroundStyle(palette.body)
                    Text("\(file.lineCount) lines · \(file.formattedSize)")
                        .font(ClaudeFonts.mono(10.5))
                        .foregroundStyle(palette.muted)
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9))
                        Text("Read-Only")
                            .font(ClaudeFonts.mono(10.5))
                    }
                    .foregroundStyle(palette.accentTeal)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(palette.codeSurfaceElevated)
                .overlay(alignment: .top) {
                    Rectangle().fill(palette.codeBorder).frame(height: 1)
                }
            }
        } else {
            emptyCodeState
        }
    }

    private func isCurrentFileActiveInSimulation(_ file: CodeFileItem) -> Bool {
        switch model.liveActivityPhase {
        case .reading(let path, _), .editingPreview(let path, _):
            return path == file.relativePath
        default:
            return false
        }
    }

    private var activeBannerLabel: String {
        switch model.liveActivityPhase {
        case .reading(_, let range):
            return "Claude is reading lines \(range.lowerBound)–\(range.upperBound)"
        case .editingPreview(_, let line):
            return "Claude is inspecting line \(line)"
        default:
            return ""
        }
    }

    private var emptyCodeState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(palette.mutedSoft)
            Text("暂无打开的代码文件")
                .font(ClaudeFonts.serif(18))
                .foregroundStyle(palette.ink)
            Text("使用 ⌘O 打开本地项目文件夹即可浏览源码。")
                .font(ClaudeFonts.sans(12.5))
                .foregroundStyle(palette.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
    }
}
