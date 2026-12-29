import SwiftUI

struct ClaudeHeaderBar: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var modePillNamespace

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    var body: some View {
        HStack(spacing: 12) {
            // Left: sidebar toggle (when collapsed) + active project/session label
            HStack(spacing: 8) {
                if !model.isSidebarVisible {
                    Spacer().frame(width: 68) // Leave clean room for macOS traffic lights

                    headerIconButton(symbol: "sidebar.left", help: "Show Sidebar (⌘\\)") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            model.isSidebarVisible = true
                        }
                    }

                    headerIconButton(symbol: "square.and.pencil", help: "New Session (⌘N)") {
                        model.createNewSession()
                    }
                }

                if let snapshot = model.projectSnapshot {
                    Button {
                        model.promptOpenProjectFolder()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.muted)
                            Text(snapshot.rootName)
                                .font(ClaudeFonts.sans(13, weight: .medium))
                                .foregroundStyle(palette.bodyStrong)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.mutedSoft)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(palette.cardSoft.opacity(palette.isDark ? 0.8 : 0.7), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(palette.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Switch Project Folder (⌘O)")
                } else if let session = model.activeSession, !session.messages.isEmpty {
                    Text(session.title)
                        .font(ClaudeFonts.sans(13, weight: .medium))
                        .foregroundStyle(palette.bodyStrong)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Center: Iconic Claude Desktop Mode Switcher (Chat | Cowork | Code)
            HStack(spacing: 2) {
                ForEach(WorkspaceMode.allCases) { mode in
                    let isSelected = model.workspaceMode == mode
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            model.workspaceMode = mode
                            if mode == .code && model.projectSnapshot != nil {
                                model.isInspectorVisible = true
                            }
                        }
                    } label: {
                        Text(mode.rawValue)
                            .font(ClaudeFonts.sans(12.5, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(isSelected ? palette.ink : palette.muted)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 5)
                            .background {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(palette.isDark ? palette.composerBg : palette.composerBg)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(palette.hairline, lineWidth: 0.8)
                                        )
                                        .shadow(color: Color.black.opacity(palette.isDark ? 0.22 : 0.05), radius: 2, y: 1)
                                        .matchedGeometryEffect(id: "ClaudeModePill", in: modePillNamespace)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(palette.isDark ? palette.sidebarBg : palette.cardBg.opacity(0.85), in: RoundedRectangle(cornerRadius: 9.5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .stroke(palette.hairlineSoft, lineWidth: 0.8)
            )

            // Right: Real Git Branch Pill, Side Chat (⌘;), Right Code/Git Inspector Toggle (⌘.)
            HStack(spacing: 8) {
                if model.gitSnapshot.isGitRepository {
                    Button {
                        model.selectedInspectorTab = .git
                        withAnimation(.easeInOut(duration: 0.2)) {
                            model.isInspectorVisible = true
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.primary)
                            Text(model.gitSnapshot.branchName)
                                .font(ClaudeFonts.mono(11.5))
                                .foregroundStyle(palette.bodyStrong)
                                .lineLimit(1)
                            if model.gitSnapshot.totalAdditions > 0 || model.gitSnapshot.totalDeletions > 0 {
                                HStack(spacing: 3) {
                                    Text("+\(model.gitSnapshot.totalAdditions)")
                                        .foregroundStyle(palette.success)
                                    Text("-\(model.gitSnapshot.totalDeletions)")
                                        .foregroundStyle(palette.error)
                                }
                                .font(ClaudeFonts.mono(10.5))
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(palette.cardSoft.opacity(palette.isDark ? 0.85 : 0.75), in: Capsule())
                        .overlay(
                            Capsule().stroke(palette.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Inspect Git Repository (Read-Only)")
                }

                headerIconButton(
                    symbol: "bubble.left.and.text.bubble.right",
                    isActive: model.isSideChatOpen,
                    help: "Side Chat (⌘;)"
                ) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        model.isSideChatOpen.toggle()
                    }
                }

                headerIconButton(
                    symbol: "sidebar.right",
                    isActive: model.isInspectorVisible,
                    help: "Toggle Code & Git Inspector (⌘.)"
                ) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        model.isInspectorVisible.toggle()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 50)
        .background {
            ZStack {
                palette.canvas
                WindowDragArea()
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairlineSoft)
                .frame(height: 1)
        }
    }

    private func headerIconButton(
        symbol: String,
        isActive: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundStyle(isActive ? palette.primary : palette.muted)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isActive ? palette.primarySoft : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
