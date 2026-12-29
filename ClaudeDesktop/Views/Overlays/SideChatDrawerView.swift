import SwiftUI

/// Replicates Claude Desktop's iconic `⌘;` Side Chat drawer for quick contextual queries without interrupting the main thread.
struct SideChatDrawerView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var inputFocused: Bool

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                ClaudeStarburstView(size: 14, color: palette.primary)
                Text("Side Chat")
                    .font(ClaudeFonts.sans(13, weight: .medium))
                    .foregroundStyle(palette.ink)
                Text("⌘;")
                    .font(ClaudeFonts.mono(10))
                    .foregroundStyle(palette.mutedSoft)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(palette.cardSoft, in: RoundedRectangle(cornerRadius: 4))
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        model.isSideChatOpen = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(palette.sidebarBg)
            .overlay(alignment: .bottom) {
                Rectangle().fill(palette.hairlineSoft).frame(height: 1)
            }

            // Messages
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if model.sideChatMessages.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("快速旁路提问")
                                .font(ClaudeFonts.serif(16))
                                .foregroundStyle(palette.ink)
                            Text("在不打断主线程分析的前提下，输入符号名、关键词或文件名即可从当前项目的真实代码中即时检索。")
                                .font(ClaudeFonts.sans(12))
                                .foregroundStyle(palette.muted)
                                .lineSpacing(3)
                        }
                        .padding(12)
                    } else {
                        ForEach(model.sideChatMessages) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.isUser ? "You" : "Claude")
                                    .font(ClaudeFonts.sans(10.5, weight: .medium))
                                    .foregroundStyle(entry.isUser ? palette.muted : palette.primary)
                                Text(entry.text)
                                    .font(ClaudeFonts.sans(12.5))
                                    .lineSpacing(3.5)
                                    .foregroundStyle(palette.bodyStrong)
                                    .textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(
                                entry.isUser ? palette.userBubbleBg : palette.cardSoft.opacity(0.6),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                    }
                }
                .padding(12)
            }
            .background(palette.canvas)

            // Input bar
            HStack(spacing: 8) {
                TextField("输入符号或关键词检索…", text: $model.sideChatInput)
                    .textFieldStyle(.plain)
                    .font(ClaudeFonts.sans(12.5))
                    .focused($inputFocused)
                    .onSubmit {
                        model.submitSideChat()
                    }

                Button {
                    model.submitSideChat()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.onPrimary)
                        .frame(width: 24, height: 24)
                        .background(palette.primary, in: RoundedRectangle(cornerRadius: 6.5))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(palette.composerBg)
            .overlay(alignment: .top) {
                Rectangle().fill(palette.hairline).frame(height: 1)
            }
        }
        .frame(width: 330, height: 390)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(palette.hairline, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.42 : 0.14), radius: 22, y: 8)
        .onAppear {
            inputFocused = true
        }
    }
}
