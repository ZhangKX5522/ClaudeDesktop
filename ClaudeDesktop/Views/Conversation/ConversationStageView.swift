import SwiftUI
import AppKit

struct ConversationStageView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    private var activeMessages: [ChatMessage] {
        model.activeSession?.messages ?? []
    }

    var body: some View {
        ZStack {
            palette.canvas.ignoresSafeArea()

            if activeMessages.isEmpty {
                welcomeEmptyStage
            } else {
                activeConversationStage
            }
        }
    }

    // MARK: - Minimal Pure Claude Desktop Welcome Screen (Greeting + Single Composer Box)

    private var welcomeEmptyStage: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 40)

            VStack(spacing: 26) {
                HStack(spacing: 12) {
                    ClaudeStarburstView(
                        size: 36,
                        color: palette.primary,
                        isAnimating: false
                    )

                    Text(welcomeHeadline)
                        .font(ClaudeFonts.serif(36, weight: .regular))
                        .tracking(-0.6)
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                ClaudeComposerView(model: model, isHeroWelcome: true)
                    .frame(maxWidth: 680)
            }
            .padding(.horizontal, 28)

            Spacer(minLength: 70)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var welcomeHeadline: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let greeting: String
        switch hour {
        case 5..<12: greeting = "Good morning"
        case 12..<18: greeting = "Good afternoon"
        default: greeting = "Good evening"
        }
        return "\(greeting), \(model.currentUserDisplayName)"
    }

    // MARK: - Active Conversation Stream

    private var activeConversationStage: some View {
        VStack(spacing: 0) {
            if model.workspaceMode == .cowork, let snapshot = model.projectSnapshot {
                coworkWorkspaceRibbon(snapshot: snapshot)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        ForEach(activeMessages) { message in
                            messageRow(message)
                                .id(message.id)
                        }

                        Color.clear
                            .frame(height: 24)
                            .id("conversation-bottom")
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 22)
                    .frame(maxWidth: 780)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: activeMessages.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo("conversation-bottom", anchor: .bottom)
                    }
                }
                .onChange(of: activeMessages.last?.toolCalls.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo("conversation-bottom", anchor: .bottom)
                    }
                }
                .onChange(of: activeMessages.last?.textContent.count) { _, newCount in
                    if let c = newCount, c % 36 == 0 {
                        proxy.scrollTo("conversation-bottom", anchor: .bottom)
                    }
                }
            }

            // Bottom Pinned Composer with Soft Cream Top Fade
            VStack(spacing: 0) {
                ClaudeComposerView(model: model, isHeroWelcome: false)
                    .frame(maxWidth: 780)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: [palette.canvas.opacity(0.0), palette.canvas.opacity(0.96), palette.canvas],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    private func coworkWorkspaceRibbon(snapshot: ProjectSnapshot) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.primary)
                Text("Cowork · \(snapshot.rootName)")
                    .font(ClaudeFonts.sans(12, weight: .medium))
                    .foregroundStyle(palette.ink)
            }

            HStack(spacing: 8) {
                ForEach(snapshot.languageBreakdown.prefix(4), id: \.language) { item in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(hex: item.language.badgeHex))
                            .frame(width: 6, height: 6)
                        Text("\(item.language.rawValue) \(item.fileCount)")
                            .font(ClaudeFonts.mono(10.5))
                            .foregroundStyle(palette.muted)
                    }
                }
            }

            Spacer()

            Text("\(snapshot.files.count) 个源码文件")
                .font(ClaudeFonts.sans(11))
                .foregroundStyle(palette.muted)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(palette.cardSoft.opacity(0.85))
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.hairlineSoft).frame(height: 1)
        }
    }

    // MARK: - Message Rendering

    @ViewBuilder
    private func messageRow(_ message: ChatMessage) -> some View {
        if message.role == .user {
            userMessageBubble(message)
        } else {
            assistantMessageBlock(message)
        }
    }

    private func userMessageBubble(_ message: ChatMessage) -> some View {
        HStack(alignment: .top, spacing: 11) {
            UserAvatarView(
                image: model.customAvatarImage,
                initials: model.currentUserInitials,
                colorHex: model.avatarColorPreset.rawValue,
                size: 26
            )
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 8) {
                if !message.attachedFilePaths.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(message.attachedFilePaths, id: \.self) { path in
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text")
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.primary)
                                Text((path as NSString).lastPathComponent)
                                    .font(ClaudeFonts.mono(11))
                                    .foregroundStyle(palette.bodyStrong)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.composerBg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(palette.hairline, lineWidth: 0.8)
                            )
                        }
                    }
                }

                Text(message.textContent)
                    .font(ClaudeFonts.sans(14.5))
                    .lineSpacing(5)
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(palette.userBubbleBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func assistantMessageBlock(_ message: ChatMessage) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if !message.thinkingText.isEmpty || message.isThinkingActive {
                thinkingAccordion(message)
            }

            if !message.toolCalls.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(message.toolCalls) { tool in
                        ToolCallCardView(
                            block: tool,
                            onToggleExpand: {
                                toggleToolCall(messageID: message.id, toolID: tool.id)
                            },
                            onOpenInInspector: {
                                openToolInInspector(tool)
                            }
                        )
                    }
                }
            }

            if !message.textContent.isEmpty {
                EditorialMarkdownView(markdown: message.textContent, fontStyle: model.chatFontStyle)
            }

            // Footer Row (Official Claude SVG Mark; morphs organically ONLY while thinking/streaming)
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    ClaudeStarburstView(size: 18, color: palette.primary, isAnimating: message.isStreaming)
                    if message.isStreaming {
                        Text(liveStatusCaption)
                            .font(ClaudeFonts.sans(12))
                            .foregroundStyle(palette.muted)
                    } else {
                        Text(message.modelLabel)
                            .font(ClaudeFonts.sans(11.5))
                            .foregroundStyle(palette.mutedSoft)
                    }
                }

                Spacer()

                if !message.isStreaming {
                    HStack(spacing: 4) {
                        messageActionButton(icon: "doc.on.doc", help: "Copy response") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(message.textContent, forType: .string)
                        }
                        messageActionButton(icon: "arrow.clockwise", help: "Analyze again") {
                            model.regenerateLastMessage()
                        }
                        messageActionButton(
                            icon: message.feedback == .thumbsUp ? "hand.thumbsup.fill" : "hand.thumbsup",
                            isActive: message.feedback == .thumbsUp,
                            help: "Helpful"
                        ) {
                            setFeedback(messageID: message.id, feedback: .thumbsUp)
                        }
                        messageActionButton(
                            icon: message.feedback == .thumbsDown ? "hand.thumbsdown.fill" : "hand.thumbsdown",
                            isActive: message.feedback == .thumbsDown,
                            help: "Not helpful"
                        ) {
                            setFeedback(messageID: message.id, feedback: .thumbsDown)
                        }
                    }
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 4)
    }

    private func thinkingAccordion(_ message: ChatMessage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                toggleThinking(messageID: message.id)
            } label: {
                HStack(spacing: 7) {
                    if message.isThinkingActive {
                        Image(systemName: "clock")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.primary)
                        Text("Thinking...")
                            .font(ClaudeFonts.sans(12.5, weight: .medium))
                            .foregroundStyle(palette.muted)
                    } else {
                        Image(systemName: "lightbulb")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.muted)
                        let secs = String(format: "%.1fs", message.thinkingDurationSeconds ?? 3.2)
                        Text("Thought for \(secs)")
                            .font(ClaudeFonts.sans(12.5, weight: .medium))
                            .foregroundStyle(palette.muted)
                    }

                    Image(systemName: message.isThinkingExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.mutedSoft)
                }
                .padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if message.isThinkingExpanded && !message.thinkingText.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(palette.hairline)
                        .frame(width: 2)

                    Text(message.thinkingText)
                        .font(ClaudeFonts.sans(13))
                        .lineSpacing(5)
                        .foregroundStyle(palette.muted)
                        .textSelection(.enabled)
                }
                .padding(.leading, 4)
                .padding(.bottom, 4)
            }
        }
    }

    private func messageActionButton(
        icon: String,
        isActive: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(isActive ? palette.primary : palette.mutedSoft)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var liveStatusCaption: String {
        switch model.liveActivityPhase {
        case .idle:
            return "Working..."
        case .thinking:
            return "Reasoning through codebase..."
        case .reading(let filePath, let range):
            return "Reading \((filePath as NSString).lastPathComponent) (L\(range.lowerBound)–\(range.upperBound))"
        case .searching(let q):
            return "Searching \"\(q)\""
        case .editingPreview(let filePath, let line):
            return "Inspecting \((filePath as NSString).lastPathComponent) · L\(line)"
        case .inspectingGit(let cmd):
            return "Running \(cmd)"
        case .writingResponse:
            return "Composing analysis..."
        }
    }

    private func toggleThinking(messageID: UUID) {
        guard let sIdx = model.sessions.firstIndex(where: { $0.id == model.activeSessionID }),
              let mIdx = model.sessions[sIdx].messages.firstIndex(where: { $0.id == messageID }) else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            model.sessions[sIdx].messages[mIdx].isThinkingExpanded.toggle()
        }
    }

    private func toggleToolCall(messageID: UUID, toolID: UUID) {
        guard let sIdx = model.sessions.firstIndex(where: { $0.id == model.activeSessionID }),
              let mIdx = model.sessions[sIdx].messages.firstIndex(where: { $0.id == messageID }),
              let tIdx = model.sessions[sIdx].messages[mIdx].toolCalls.firstIndex(where: { $0.id == toolID }) else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            model.sessions[sIdx].messages[mIdx].toolCalls[tIdx].isExpanded.toggle()
        }
    }

    private func setFeedback(messageID: UUID, feedback: MessageFeedback) {
        guard let sIdx = model.sessions.firstIndex(where: { $0.id == model.activeSessionID }),
              let mIdx = model.sessions[sIdx].messages.firstIndex(where: { $0.id == messageID }) else { return }
        if model.sessions[sIdx].messages[mIdx].feedback == feedback {
            model.sessions[sIdx].messages[mIdx].feedback = nil
        } else {
            model.sessions[sIdx].messages[mIdx].feedback = feedback
        }
    }

    private func openToolInInspector(_ tool: ToolCallBlock) {
        if let diff = tool.diffFile {
            model.inspectDiff(diff, sourceLabel: tool.diffSourceLabel ?? "Real Git Diff")
        } else if let path = tool.filePath,
                  let file = model.projectSnapshot?.file(matchingRelativePath: path) {
            model.openCodeFile(file, highlightRange: tool.lineRange)
        }
    }
}
