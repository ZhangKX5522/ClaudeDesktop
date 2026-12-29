import SwiftUI
import AppKit

struct ConversationStageView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var isPinnedToBottom: Bool = true
    @State private var scrollViewportHeight: CGFloat = 0
    @State private var bottomMarkerMaxY: CGFloat = 0
    @State private var hoveredThinkingMessageID: UUID?

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    private var activeMessages: [ChatMessage] {
        model.activeSession?.messages ?? []
    }

    private struct AutoScrollTrigger: Equatable {
        let sessionID: UUID?
        let messageCount: Int
        let lastThinkingBucket: Int
        let lastThinkingExpanded: Bool
        let lastToolCount: Int
        let lastToolStreamedLines: Int
        let lastToolExpandedMask: Int
        let lastTextBucket: Int
        let isThinkingActive: Bool
        let isStreaming: Bool
    }

    private var autoScrollTrigger: AutoScrollTrigger {
        let last = activeMessages.last
        let toolLines = last?.toolCalls.reduce(0) { $0 + $1.streamedLineCount } ?? 0
        let expandedMask = last?.toolCalls.enumerated().reduce(0) { acc, pair in
            acc | ((pair.element.isExpanded ? 1 : 0) << min(pair.offset, 30))
        } ?? 0
        return AutoScrollTrigger(
            sessionID: model.activeSessionID,
            messageCount: activeMessages.count,
            lastThinkingBucket: (last?.thinkingText.count ?? 0) / 10,
            lastThinkingExpanded: last?.isThinkingExpanded ?? false,
            lastToolCount: last?.toolCalls.count ?? 0,
            lastToolStreamedLines: toolLines,
            lastToolExpandedMask: expandedMask,
            lastTextBucket: (last?.textContent.count ?? 0) / 6,
            isThinkingActive: last?.isThinkingActive ?? false,
            isStreaming: last?.isStreaming ?? false
        )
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

    // MARK: - Active Conversation Stream with Reliable Bottom Auto-Follow

    private var activeConversationStage: some View {
        VStack(spacing: 0) {
            if model.workspaceMode == .cowork, let snapshot = model.projectSnapshot {
                coworkWorkspaceRibbon(snapshot: snapshot)
            }

            ScrollViewReader { proxy in
                ZStack(alignment: .bottom) {
                    ScrollView {
                        // VStack (rather than LazyVStack) gives deterministic height measurement on macOS
                        // so proxy.scrollTo("conversation-bottom", anchor: .bottom) always lands accurately.
                        VStack(alignment: .leading, spacing: 26) {
                            ForEach(activeMessages) { message in
                                messageRow(message)
                                    .id(message.id)
                            }

                            Color.clear
                                .frame(height: 16)
                                .id("conversation-bottom")
                                .background(
                                    GeometryReader { geo in
                                        Color.clear.preference(
                                            key: BottomMarkerMaxYKey.self,
                                            value: geo.frame(in: .named("conversation-scroll")).maxY
                                        )
                                    }
                                )
                        }
                        .padding(.horizontal, 28)
                        .padding(.top, 22)
                        .padding(.bottom, 8)
                        .frame(maxWidth: 780)
                        .frame(maxWidth: .infinity)
                    }
                    .coordinateSpace(name: "conversation-scroll")
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(
                                key: ViewportHeightKey.self,
                                value: geo.size.height
                            )
                        }
                    )
                    .onPreferenceChange(ViewportHeightKey.self) { height in
                        scrollViewportHeight = height
                        updatePinnedStatus()
                    }
                    .onPreferenceChange(BottomMarkerMaxYKey.self) { maxY in
                        bottomMarkerMaxY = maxY
                        updatePinnedStatus()
                    }
                    .onAppear {
                        isPinnedToBottom = true
                        scrollToBottom(proxy: proxy, animated: false)
                    }
                    .onChange(of: model.activeSessionID) { _, _ in
                        isPinnedToBottom = true
                        scrollToBottom(proxy: proxy, animated: false)
                    }
                    .onChange(of: activeMessages.count) { _, _ in
                        isPinnedToBottom = true
                        scrollToBottom(proxy: proxy, animated: true)
                    }
                    .onChange(of: autoScrollTrigger) { _, _ in
                        guard isPinnedToBottom else { return }
                        scrollToBottom(proxy: proxy, animated: true)
                    }

                    // Subtle floating "scroll to latest" button when the user scrolled up manually
                    if !isPinnedToBottom {
                        Button {
                            isPinnedToBottom = true
                            scrollToBottom(proxy: proxy, animated: true)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.down")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text("最新消息")
                                    .font(ClaudeFonts.sans(11.5, weight: .medium))
                            }
                            .foregroundStyle(palette.bodyStrong)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(palette.composerBg, in: Capsule())
                            .overlay(Capsule().stroke(palette.hairline, lineWidth: 1))
                            .shadow(color: Color.black.opacity(0.08), radius: 8, y: 2)
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 12)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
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

    private func updatePinnedStatus() {
        guard scrollViewportHeight > 0, bottomMarkerMaxY > 0 else { return }
        let distanceFromBottom = bottomMarkerMaxY - scrollViewportHeight
        if distanceFromBottom <= 96 {
            if !isPinnedToBottom {
                isPinnedToBottom = true
            }
        } else if distanceFromBottom > 180 {
            if isPinnedToBottom && !model.isGenerating {
                isPinnedToBottom = false
            } else if distanceFromBottom > 340 {
                // User deliberately scrolled far up while streaming; respect manual reading position
                isPinnedToBottom = false
            }
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy, animated: Bool) {
        DispatchQueue.main.async {
            if animated {
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo("conversation-bottom", anchor: .bottom)
                }
            } else {
                proxy.scrollTo("conversation-bottom", anchor: .bottom)
            }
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
            // 1. Official Claude Thinking Button (8-frame stop-motion sprite + shimmer "Thinking" text + hover chevron)
            if !message.thinkingText.isEmpty || message.isThinkingActive {
                thinkingAccordion(message)
            }

            // 2. Real Code & Git Tool Call Cards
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

            // 3. Editorial Markdown Prose
            if !message.textContent.isEmpty {
                EditorialMarkdownView(markdown: message.textContent, fontStyle: model.chatFontStyle)
            }

            // 4. Footer Row:
            //    - During non-thinking active streaming: official 15-frame petal-burst Claude sprite + shimmer status
            //    - Once finished: static official claude.svg mark + model label + action icons
            if !(message.isStreaming && message.isThinkingActive) {
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        ClaudeStarburstView(
                            size: message.isStreaming ? 20 : 17,
                            color: palette.primary,
                            isAnimating: message.isStreaming,
                            animationKind: .fifteenFrame
                        )

                        if message.isStreaming {
                            ClaudeShimmerText(text: liveStatusCaption, fontSize: 13.5)
                        } else {
                            Text(message.modelLabel)
                                .font(ClaudeFonts.sans(11.5))
                                .foregroundStyle(palette.mutedSoft)
                        }
                    }

                    Spacer()

                    if !message.isStreaming {
                        HStack(spacing: 4) {
                            messageActionButton(icon: "doc.on.doc", help: "复制回复") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(message.textContent, forType: .string)
                            }
                            messageActionButton(icon: "arrow.clockwise", help: "重新分析") {
                                model.regenerateLastMessage()
                            }
                            messageActionButton(
                                icon: message.feedback == .thumbsUp ? "hand.thumbsup.fill" : "hand.thumbsup",
                                isActive: message.feedback == .thumbsUp,
                                help: "有帮助"
                            ) {
                                setFeedback(messageID: message.id, feedback: .thumbsUp)
                            }
                            messageActionButton(
                                icon: message.feedback == .thumbsDown ? "hand.thumbsdown.fill" : "hand.thumbsdown",
                                isActive: message.feedback == .thumbsDown,
                                help: "无帮助"
                            ) {
                                setFeedback(messageID: message.id, feedback: .thumbsDown)
                            }
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 4)
    }

    /// Faithful recreation of the official Claude Thinking toggle button:
    /// 20x20 8-frame sprite filmstrip (`1.2s steps(8)`) + 2.25s shimmering serif "Thinking" text + hover chevron.
    private func thinkingAccordion(_ message: ChatMessage) -> some View {
        let isHovering = hoveredThinkingMessageID == message.id

        return VStack(alignment: .leading, spacing: 8) {
            Button {
                toggleThinking(messageID: message.id)
            } label: {
                HStack(spacing: 8) {
                    if message.isThinkingActive {
                        ClaudeStarburstView(
                            size: 20,
                            color: palette.primary,
                            isAnimating: true,
                            animationKind: .eightFrame
                        )
                        ClaudeShimmerText(text: "Thinking", fontSize: 14)

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color(hex: "#7B7974"))
                            .opacity(isHovering ? 1.0 : 0.0)
                            .animation(.easeInOut(duration: 0.2), value: isHovering)
                    } else {
                        Image(systemName: "lightbulb")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.muted)
                        let secs = String(format: "%.1fs", message.thinkingDurationSeconds ?? 3.2)
                        Text("Thought for \(secs)")
                            .font(ClaudeFonts.serif(13.5, weight: .medium))
                            .foregroundStyle(palette.muted)

                        Image(systemName: message.isThinkingExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.mutedSoft)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isHovering ? palette.cardSoft.opacity(0.9) : Color.clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                hoveredThinkingMessageID = hovering ? message.id : (hoveredThinkingMessageID == message.id ? nil : hoveredThinkingMessageID)
            }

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
                .padding(.leading, 12)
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
            return "Thinking"
        case .thinking:
            return "Thinking"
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

private struct ViewportHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct BottomMarkerMaxYKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
