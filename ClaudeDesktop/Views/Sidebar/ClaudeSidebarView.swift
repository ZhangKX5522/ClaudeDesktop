import SwiftUI

struct ClaudeSidebarView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredSessionID: UUID?

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    private var filteredSessions: [ConversationSession] {
        let q = model.sidebarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return model.sessions }
        return model.sessions.filter {
            $0.title.lowercased().contains(q)
            || ($0.projectName?.lowercased().contains(q) ?? false)
            || ($0.branchName?.lowercased().contains(q) ?? false)
        }
    }

    private var pinnedSessions: [ConversationSession] {
        filteredSessions.filter { $0.isPinned }
    }

    private var recentSessions: [ConversationSession] {
        filteredSessions.filter { !$0.isPinned }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top bar aligned seamlessly with macOS traffic lights
            HStack(spacing: 8) {
                Spacer().frame(width: 68)
                Spacer()

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        model.isSidebarVisible = false
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(palette.muted)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("隐藏侧边栏 (⌘\\)")
            }
            .padding(.horizontal, 12)
            .frame(height: 50)
            .background(WindowDragArea())

            // Wordmark & Primary Actions
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    ClaudeStarburstView(size: 18, color: palette.primary, isAnimating: false)
                    Text("Claude")
                        .font(ClaudeFonts.serif(19, weight: .regular))
                        .tracking(-0.4)
                        .foregroundStyle(palette.ink)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

                sidebarPrimaryAction(
                    icon: "plus",
                    title: "New session",
                    shortcut: "⌘N",
                    isAccent: true
                ) {
                    model.createNewSession()
                }

                sidebarPrimaryAction(
                    icon: "magnifyingglass",
                    title: "Search",
                    shortcut: "⌘K",
                    isAccent: false
                ) {
                    model.isCommandPaletteOpen = true
                }

                sidebarPrimaryAction(
                    icon: "folder.badge.plus",
                    title: model.projectSnapshot == nil ? "Open project folder" : "Switch project folder",
                    shortcut: "⌘O",
                    isAccent: false
                ) {
                    model.promptOpenProjectFolder()
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 10)

            // Active Isolated Workspace Summary Card
            if let snapshot = model.projectSnapshot {
                activeProjectCard(snapshot: snapshot)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }

            Divider()
                .overlay(palette.hairlineSoft)
                .padding(.horizontal, 12)

            // Sessions List
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if !pinnedSessions.isEmpty {
                        sectionHeader("Pinned")
                        ForEach(pinnedSessions) { session in
                            sessionRow(session)
                        }
                    }

                    if !recentSessions.isEmpty {
                        sectionHeader("Recents")
                        ForEach(recentSessions) { session in
                            sessionRow(session)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
            }

            Spacer(minLength: 0)

            // Live Timed Sweep Pill (shown subtly when scheduled timed loop is active)
            if model.isTimedSessionRunning {
                timedSessionPill
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            // Bottom Profile Footer (supports custom username & custom avatar)
            sidebarFooter
        }
        .frame(width: 258)
        .background(palette.sidebarBg)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(palette.hairline)
                .frame(width: 1)
        }
    }

    private func sidebarPrimaryAction(
        icon: String,
        title: String,
        shortcut: String,
        isAccent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        SidebarActionButton(
            icon: icon,
            title: title,
            shortcut: shortcut,
            isAccent: isAccent,
            palette: palette,
            action: action
        )
    }

    private func activeProjectCard(snapshot: ProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.primary)
                Text(snapshot.rootName)
                    .font(ClaudeFonts.sans(12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                Spacer()
                HStack(spacing: 3) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8.5))
                    Text("RO")
                        .font(ClaudeFonts.mono(9.5))
                }
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(palette.canvas.opacity(0.9), in: Capsule())
            }

            HStack(spacing: 8) {
                Text("\(snapshot.files.count) code files")
                    .font(ClaudeFonts.sans(11))
                    .foregroundStyle(palette.muted)

                if model.gitSnapshot.isGitRepository {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 9.5))
                        Text(model.gitSnapshot.branchName)
                            .font(ClaudeFonts.mono(10.5))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.body)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(palette.cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.hairline, lineWidth: 1)
        )
    }

    private var timedSessionPill: some View {
        Button {
            model.isSettingsOpen = true
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "timer")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.primary)
                VStack(alignment: .leading, spacing: 1) {
                    Text("定时巡检 · 剩余 \(model.formattedRemainingTime)")
                        .font(ClaudeFonts.mono(10.5, weight: .medium))
                        .foregroundStyle(palette.ink)
                    if !model.sweepFiles.isEmpty {
                        Text("第 \(model.sweepRound) 轮 · \(model.sweptCountInCurrentRound)/\(model.sweepFiles.count) 文件")
                            .font(ClaudeFonts.sans(10))
                            .foregroundStyle(palette.muted)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(palette.composerBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(palette.primary.opacity(0.35), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help("点击打开定时工作设置")
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(ClaudeFonts.sans(11, weight: .medium))
            .foregroundStyle(palette.mutedSoft)
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 4)
    }

    private func sessionRow(_ session: ConversationSession) -> some View {
        let isSelected = model.activeSessionID == session.id
        let isHovered = hoveredSessionID == session.id

        return Button {
            model.selectSession(session.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    if session.isGenerating {
                        Circle()
                            .fill(palette.primary)
                            .frame(width: 6.5, height: 6.5)
                    } else if session.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.mutedSoft)
                    }

                    Text(session.title)
                        .font(ClaudeFonts.sans(13, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(isSelected ? palette.ink : palette.body)
                        .lineLimit(1)

                    Spacer(minLength: 4)
                }

                if session.projectName != nil || session.branchName != nil {
                    HStack(spacing: 6) {
                        if let proj = session.projectName {
                            Text(proj)
                                .font(ClaudeFonts.sans(11))
                                .foregroundStyle(palette.mutedSoft)
                                .lineLimit(1)
                        }
                        if let branch = session.branchName {
                            Text("· \(branch)")
                                .font(ClaudeFonts.mono(10))
                                .foregroundStyle(palette.mutedSoft)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 2)
                        if session.additions > 0 || session.deletions > 0 {
                            HStack(spacing: 3) {
                                Text("+\(session.additions)")
                                    .foregroundStyle(palette.success)
                                Text("-\(session.deletions)")
                                    .foregroundStyle(palette.error)
                            }
                            .font(ClaudeFonts.mono(10))
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? palette.sidebarSelected : (isHovered ? palette.sidebarHover : .clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            hoveredSessionID = inside ? session.id : (hoveredSessionID == session.id ? nil : hoveredSessionID)
        }
        .contextMenu {
            Button(session.isPinned ? "取消置顶" : "置顶会话") {
                model.togglePinSession(session.id)
            }
            Divider()
            Button("删除会话", role: .destructive) {
                model.deleteSession(session.id)
            }
        }
    }

    private var sidebarFooter: some View {
        HStack(spacing: 9) {
            Button {
                model.isSettingsOpen = true
            } label: {
                HStack(spacing: 9) {
                    UserAvatarView(
                        image: model.customAvatarImage,
                        initials: model.currentUserInitials,
                        colorHex: model.avatarColorPreset.rawValue,
                        size: 28
                    )

                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.currentUserDisplayName)
                            .font(ClaudeFonts.sans(12.5, weight: .medium))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                        Text("Max plan")
                            .font(ClaudeFonts.sans(10.5))
                            .foregroundStyle(palette.muted)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("编辑个人资料与头像")

            Spacer(minLength: 4)

            Button {
                model.isSettingsOpen = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.muted)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("设置 (⌘,)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.hairlineSoft)
                .frame(height: 1)
        }
    }
}

private struct SidebarActionButton: View {
    let icon: String
    let title: String
    let shortcut: String
    let isAccent: Bool
    let palette: ClaudePalette
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    if isAccent {
                        Circle()
                            .fill(palette.primary)
                            .frame(width: 20, height: 20)
                        Image(systemName: icon)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(palette.onPrimary)
                    } else {
                        Image(systemName: icon)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(palette.muted)
                            .frame(width: 20, height: 20)
                    }
                }

                Text(title)
                    .font(ClaudeFonts.sans(13, weight: isAccent ? .medium : .regular))
                    .foregroundStyle(isAccent ? palette.ink : palette.body)
                    .lineLimit(1)

                Spacer()

                if isHovering {
                    Text(shortcut)
                        .font(ClaudeFonts.mono(10.5))
                        .foregroundStyle(palette.mutedSoft)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovering ? palette.sidebarHover : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
