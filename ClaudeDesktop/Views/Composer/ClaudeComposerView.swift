import SwiftUI
import AppKit

struct ClaudeComposerView: View {
    @Bindable var model: AppModel
    var isHeroWelcome: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isTextFocused: Bool
    @State private var isFilePickerPresented = false
    @State private var isModelPickerPresented = false
    @State private var filePickerSearch = ""

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    private var canSubmit: Bool {
        !model.composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.projectSnapshot != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Attached real project files row
            if !model.attachedFiles.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(model.attachedFiles) { file in
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(Color(hex: file.language.badgeHex))
                                    .frame(width: 6.5, height: 6.5)
                                Text(file.fileName)
                                    .font(ClaudeFonts.mono(11.5))
                                    .foregroundStyle(palette.bodyStrong)
                                Button {
                                    model.attachedFiles.removeAll { $0.id == file.id }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(palette.muted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(palette.cardSoft, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(palette.hairline, lineWidth: 0.8)
                            )
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
            }

            // Multi-line composer input with Enter-to-send & Shift+Enter newline
            ZStack(alignment: .topLeading) {
                if model.composerText.isEmpty {
                    Text(placeholderText)
                        .font(ClaudeFonts.sans(14.5))
                        .foregroundStyle(palette.mutedSoft)
                        .padding(.horizontal, 19)
                        .padding(.top, model.attachedFiles.isEmpty ? 14 : 4)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $model.composerText)
                    .font(ClaudeFonts.sans(14.5))
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .focused($isTextFocused)
                    .frame(minHeight: isHeroWelcome ? 56 : 38, maxHeight: 140)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.top, model.attachedFiles.isEmpty ? 12 : 4)
                    .onKeyPress(keys: [.return]) { press in
                        if press.modifiers.contains(.shift) {
                            return .ignored
                        }
                        if canSubmit {
                            model.submitComposer()
                            return .handled
                        }
                        return .ignored
                    }
            }

            // Bottom Composer Toolbar
            HStack(spacing: 8) {
                // Attach real code file (+) or open project folder
                Button {
                    if model.projectSnapshot == nil {
                        model.promptOpenProjectFolder()
                    } else {
                        isFilePickerPresented.toggle()
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .frame(width: 28, height: 28)
                        .background(palette.cardSoft.opacity(0.65), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(palette.hairlineSoft, lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
                .help(model.projectSnapshot == nil ? "打开项目文件夹 (⌘O)" : "附加项目中的代码文件")
                .popover(isPresented: $isFilePickerPresented, arrowEdge: .top) {
                    attachFilePopover
                }

                // Extended Thinking Toggle Pill
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        model.extendedThinkingEnabled.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "clock.arrow.2.circlepath")
                            .font(.system(size: 11))
                        Text("Extended thinking")
                            .font(ClaudeFonts.sans(11.5, weight: .medium))
                    }
                    .foregroundStyle(model.extendedThinkingEnabled ? palette.primary : palette.muted)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(model.extendedThinkingEnabled ? palette.primarySoft : .clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(model.extendedThinkingEnabled ? palette.primary.opacity(0.32) : palette.hairlineSoft, lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
                .help("切换深度思考轨迹")

                Spacer(minLength: 4)

                // Model Selector Popover (Latest Claude 5.x Models)
                Button {
                    isModelPickerPresented.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text(model.selectedModel.shortName)
                            .font(ClaudeFonts.sans(12.5, weight: .medium))
                            .foregroundStyle(palette.body)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.muted)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isModelPickerPresented ? palette.cardSoft : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $isModelPickerPresented, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(ClaudeModelChoice.allCases) { choice in
                            let selected = model.selectedModel == choice
                            Button {
                                model.selectedModel = choice
                                isModelPickerPresented = false
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(choice.rawValue)
                                            .font(ClaudeFonts.sans(13, weight: .medium))
                                            .foregroundStyle(palette.ink)
                                        Text(choice.tagline)
                                            .font(ClaudeFonts.sans(11))
                                            .foregroundStyle(palette.muted)
                                    }
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(palette.primary)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? palette.sidebarSelected : .clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .frame(width: 270)
                    .background(palette.canvas)
                }

                // Send / Stop Coral Action Button
                if model.isGenerating {
                    Button {
                        model.stopSimulation(stopTimerToo: true)
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.onPrimary)
                            .frame(width: 31, height: 31)
                            .background(palette.primary, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("停止生成 (Esc)")
                } else {
                    Button {
                        if model.projectSnapshot == nil {
                            model.promptOpenProjectFolder()
                        } else {
                            model.submitComposer()
                        }
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(canSubmit ? palette.onPrimary : palette.mutedSoft)
                            .frame(width: 31, height: 31)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(canSubmit ? palette.primary : palette.hairline)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSubmit && model.projectSnapshot != nil)
                    .help("发送 (Return)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .background(palette.composerBg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    isTextFocused ? palette.primary.opacity(0.65) : palette.composerBorder,
                    lineWidth: isTextFocused ? 1.2 : 1
                )
        )
        .shadow(
            color: isTextFocused ? palette.primary.opacity(0.11) : Color.black.opacity(0.055),
            radius: isTextFocused ? 8 : 10,
            y: isTextFocused ? 2 : 3
        )
    }

    private var placeholderText: String {
        if let snapshot = model.projectSnapshot {
            return "询问 Claude 分析 \(snapshot.rootName) 中的代码..."
        }
        return "How can I help you today?"
    }

    private var attachFilePopover: some View {
        let allFiles = model.projectSnapshot?.files ?? []
        let query = filePickerSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = query.isEmpty ? Array(allFiles.prefix(40)) : allFiles.filter {
            $0.relativePath.lowercased().contains(query)
        }.prefix(40).map { $0 }

        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.muted)
                TextField("筛选代码文件...", text: $filePickerSearch)
                    .textFieldStyle(.plain)
                    .font(ClaudeFonts.sans(12.5))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(palette.cardSoft, in: RoundedRectangle(cornerRadius: 8))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(filtered) { file in
                        let alreadyAdded = model.attachedFiles.contains(where: { $0.id == file.id })
                        Button {
                            if alreadyAdded {
                                model.attachedFiles.removeAll { $0.id == file.id }
                            } else {
                                model.attachedFiles.append(file)
                            }
                            isFilePickerPresented = false
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(Color(hex: file.language.badgeHex))
                                    .frame(width: 6.5, height: 6.5)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(file.fileName)
                                        .font(ClaudeFonts.sans(12.5, weight: .medium))
                                        .foregroundStyle(palette.ink)
                                    Text(file.relativePath)
                                        .font(ClaudeFonts.mono(10.5))
                                        .foregroundStyle(palette.muted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if alreadyAdded {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(palette.primary)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 260)
        }
        .padding(10)
        .frame(width: 320)
        .background(palette.canvas)
    }
}
