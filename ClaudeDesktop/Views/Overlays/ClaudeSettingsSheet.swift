import SwiftUI

struct ClaudeSettingsSheet: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    private var palette: ClaudePalette { .forScheme(colorScheme) }
    private let timerPresets: [Int] = [15, 30, 60, 120]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 9) {
                    ClaudeStarburstView(size: 18, color: palette.primary)
                    Text("设置")
                        .font(ClaudeFonts.serif(22, weight: .medium))
                        .tracking(-0.3)
                        .foregroundStyle(palette.ink)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.muted)
                        .frame(width: 28, height: 28)
                        .background(palette.cardSoft, in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .background(palette.sidebarBg)
            .overlay(alignment: .bottom) {
                Rectangle().fill(palette.hairline).frame(height: 1)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 1. Custom User Profile (Name & Avatar)
                    settingsSection(title: "个人资料（用户名与头像）") {
                        HStack(spacing: 16) {
                            UserAvatarView(
                                image: model.customAvatarImage,
                                initials: model.currentUserInitials,
                                colorHex: model.avatarColorPreset.rawValue,
                                size: 54
                            )

                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Button("选择头像图片…") {
                                        model.pickCustomAvatarImage()
                                    }
                                    .font(ClaudeFonts.sans(12, weight: .medium))
                                    .foregroundStyle(palette.onPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(palette.primary, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .buttonStyle(.plain)

                                    if model.customAvatarImage != nil {
                                        Button("恢复默认头像") {
                                            model.removeCustomAvatarImage()
                                        }
                                        .font(ClaudeFonts.sans(12, weight: .medium))
                                        .foregroundStyle(palette.body)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(palette.composerBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(palette.hairline, lineWidth: 1)
                                        )
                                        .buttonStyle(.plain)
                                    }
                                }

                                // Monogram Color Swatches
                                HStack(spacing: 7) {
                                    Text("字母头像色")
                                        .font(ClaudeFonts.sans(11))
                                        .foregroundStyle(palette.muted)

                                    ForEach(AvatarColorPreset.allCases) { preset in
                                        let isSelected = model.avatarColorPreset == preset && model.customAvatarImage == nil
                                        Button {
                                            model.removeCustomAvatarImage()
                                            model.avatarColorPreset = preset
                                        } label: {
                                            Circle()
                                                .fill(Color(hex: preset.rawValue))
                                                .frame(width: 18, height: 18)
                                                .overlay(
                                                    Circle()
                                                        .stroke(isSelected ? palette.primary : Color.clear, lineWidth: 2)
                                                        .padding(-2.5)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                        .help(preset.title)
                                    }
                                }
                            }
                            Spacer()
                        }

                        Divider().overlay(palette.hairlineSoft)

                        settingsRow(title: "显示名称", subtitle: "展示在首页问候语、侧边栏底部及对话气泡中") {
                            TextField("Claude User", text: $model.customUserName)
                                .textFieldStyle(.plain)
                                .font(ClaudeFonts.sans(13))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(width: 210)
                                .background(palette.composerBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(palette.hairline, lineWidth: 1)
                                )
                        }
                    }

                    // 2. Scheduled Timed Continuous Work Loop (Requirement #7)
                    settingsSection(title: "定时连续工作（全项目源码轮询循环）") {
                        settingsRow(
                            title: "启用定时连续工作",
                            subtitle: "在定时期间内持续轮流分析项目中的每个代码文件并自动循环，屏幕始终保持工作状态直至计时结束"
                        ) {
                            Toggle("", isOn: $model.timedWorkEnabled)
                                .toggleStyle(.switch)
                                .tint(palette.primary)
                        }

                        Divider().overlay(palette.hairlineSoft)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Text("定时时长")
                                    .font(ClaudeFonts.sans(13, weight: .medium))
                                    .foregroundStyle(palette.ink)

                                Spacer()

                                ForEach(timerPresets, id: \.self) { mins in
                                    let selected = model.timedWorkDurationMinutes == mins
                                    Button {
                                        model.timedWorkDurationMinutes = mins
                                    } label: {
                                        Text(mins >= 60 ? "\(mins / 60) 小时" : "\(mins) 分钟")
                                            .font(ClaudeFonts.sans(11.5, weight: selected ? .medium : .regular))
                                            .foregroundStyle(selected ? palette.onPrimary : palette.body)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .fill(selected ? palette.primary : palette.composerBg)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .stroke(selected ? Color.clear : palette.hairline, lineWidth: 1)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            HStack(spacing: 10) {
                                Text("自定义分钟数")
                                    .font(ClaudeFonts.sans(12))
                                    .foregroundStyle(palette.muted)

                                Stepper(
                                    value: $model.timedWorkDurationMinutes,
                                    in: 1...480,
                                    step: 5
                                ) {
                                    Text("\(model.timedWorkDurationMinutes) 分钟")
                                        .font(ClaudeFonts.mono(12, weight: .medium))
                                        .foregroundStyle(palette.ink)
                                        .frame(width: 72, alignment: .trailing)
                                }

                                Spacer()

                                if model.isTimedSessionRunning {
                                    Button("停止定时任务") {
                                        model.stopTimedWorkSession(cancelCurrentTurn: true)
                                    }
                                    .font(ClaudeFonts.sans(12, weight: .medium))
                                    .foregroundStyle(palette.error)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(palette.diffDelBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .buttonStyle(.plain)
                                } else {
                                    Button("立即开始定时工作") {
                                        if model.projectSnapshot == nil {
                                            dismiss()
                                            model.promptOpenProjectFolder()
                                        } else {
                                            model.startTimedWorkSession()
                                        }
                                    }
                                    .font(ClaudeFonts.sans(12, weight: .medium))
                                    .foregroundStyle(palette.onPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(palette.primary, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .buttonStyle(.plain)
                                }
                            }

                            // Live Countdown & Sweep Status Bar
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(model.isTimedSessionRunning ? palette.primary : palette.mutedSoft)
                                    .frame(width: 7.5, height: 7.5)
                                if model.isTimedSessionRunning {
                                    Text("运行中 · 剩余 \(model.formattedRemainingTime) · 第 \(model.sweepRound) 轮（已巡检 \(model.sweptCountInCurrentRound)/\(max(1, model.sweepFiles.count)) 个文件）")
                                        .font(ClaudeFonts.mono(11))
                                        .foregroundStyle(palette.bodyStrong)
                                } else if model.timedSessionFinishedNotice {
                                    Text("上次定时巡检已按时完成（共完成 \(model.totalSweptTurns) 轮文件分析）")
                                        .font(ClaudeFonts.sans(11.5))
                                        .foregroundStyle(palette.success)
                                } else {
                                    Text("未开始定时 · 打开项目文件夹后将按当前设置自动巡检所有代码文件")
                                        .font(ClaudeFonts.sans(11.5))
                                        .foregroundStyle(palette.muted)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(palette.composerBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(palette.hairlineSoft, lineWidth: 1)
                            )
                        }
                    }

                    // 3. Model, Pacing & Typography
                    settingsSection(title: "模型、输出节奏与排版") {
                        settingsRow(title: "默认模型", subtitle: "最新一代 Claude 5.x 系列") {
                            Picker("", selection: $model.selectedModel) {
                                ForEach(ClaudeModelChoice.allCases) { choice in
                                    Text(choice.shortName).tag(choice)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(width: 150)
                        }

                        Divider().overlay(palette.hairlineSoft)

                        settingsRow(title: "吐字与阅读节奏", subtitle: "贴近强模型深度思考时的从容输出速度") {
                            claudeSegmentedPicker(
                                items: SimulationPace.allCases,
                                selection: $model.simulationPace,
                                label: { $0.rawValue }
                            )
                        }

                        Divider().overlay(palette.hairlineSoft)

                        settingsRow(title: "正文字体风格", subtitle: "所有中文字符已统一为 Noto Serif SC") {
                            claudeSegmentedPicker(
                                items: ChatFontStyle.allCases,
                                selection: $model.chatFontStyle,
                                label: { $0.rawValue }
                            )
                        }
                    }

                    // 4. Foreground Sleep Prevention & Read-Only Guard
                    settingsSection(title: "防休眠与只读安全隔离") {
                        settingsRow(
                            title: "前台运行时阻止系统休眠",
                            subtitle: "处于前台时防止 Mac 熄屏与睡眠；退出前台后立即恢复默认策略"
                        ) {
                            Toggle("", isOn: Binding(
                                get: { model.sleepManager.isEnabled },
                                set: { model.sleepManager.isEnabled = $0 }
                            ))
                            .toggleStyle(.switch)
                            .tint(palette.primary)
                        }

                        HStack(spacing: 8) {
                            Circle()
                                .fill(model.sleepManager.isPreventingSleep ? palette.accentTeal : palette.mutedSoft)
                                .frame(width: 7.5, height: 7.5)
                            Text(model.sleepManager.isPreventingSleep
                                 ? "前台防休眠断言生效中（IOKit ID: \(model.sleepManager.activeAssertionID.map(String.init) ?? "Active")）"
                                 : "待机中（退出前台自动恢复系统默认休眠）")
                                .font(ClaudeFonts.mono(11))
                                .foregroundStyle(palette.muted)
                            Spacer()
                        }

                        Divider().overlay(palette.hairlineSoft)

                        VStack(alignment: .leading, spacing: 6) {
                            auditRow(label: "已选目录", value: model.projectSnapshot?.rootPath ?? "未选择文件夹（零文件系统访问）")
                            auditRow(label: "代码过滤", value: model.projectSnapshot.map { "已加载 \($0.files.count) 个代码文件 · 已排除 \($0.excludedDocCount) 个文档文件" } ?? "仅读取代码类文件，排除文档")
                            auditRow(label: "Git 状态", value: model.gitSnapshot.isGitRepository ? "只读模式 (--no-optional-locks) · 分支: \(model.gitSnapshot.branchName)" : "当前目录无本地 .git 仓库")
                        }
                    }
                }
                .padding(22)
            }
            .background(palette.canvas)
        }
        .frame(width: 610, height: 640)
    }

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(ClaudeFonts.sans(12.5, weight: .semibold))
                .foregroundStyle(palette.muted)
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(14)
            .background(palette.cardSoft.opacity(0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(palette.hairline, lineWidth: 1)
            )
        }
    }

    private func settingsRow<Control: View>(title: String, subtitle: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ClaudeFonts.sans(13.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                Text(subtitle)
                    .font(ClaudeFonts.sans(11.5))
                    .foregroundStyle(palette.muted)
            }
            Spacer()
            control()
        }
    }

    private func claudeSegmentedPicker<T: Identifiable & Equatable>(
        items: [T],
        selection: Binding<T>,
        label: @escaping (T) -> String
    ) -> some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                let selected = selection.wrappedValue == item
                Button {
                    selection.wrappedValue = item
                } label: {
                    Text(label(item))
                        .font(ClaudeFonts.sans(11.5, weight: selected ? .medium : .regular))
                        .foregroundStyle(selected ? palette.onPrimary : palette.body)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                .fill(selected ? palette.primary : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(palette.composerBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(palette.hairline, lineWidth: 1)
        )
    }

    private func auditRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(ClaudeFonts.sans(11.5, weight: .medium))
                .foregroundStyle(palette.muted)
                .frame(width: 74, alignment: .leading)
            Text(value)
                .font(ClaudeFonts.mono(11))
                .foregroundStyle(palette.bodyStrong)
                .textSelection(.enabled)
            Spacer()
        }
    }
}
