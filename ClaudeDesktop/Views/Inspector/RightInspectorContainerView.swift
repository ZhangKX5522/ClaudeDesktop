import SwiftUI

struct RightInspectorContainerView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var dragStartWidth: CGFloat?

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    var body: some View {
        HStack(spacing: 0) {
            // Smooth draggable split divider
            Rectangle()
                .fill(palette.hairline)
                .frame(width: 1)
                .overlay {
                    Color.clear
                        .frame(width: 8)
                        .contentShape(Rectangle())
                        .onHover { inside in
                            if inside {
                                NSCursor.resizeLeftRight.push()
                            } else {
                                NSCursor.pop()
                            }
                        }
                        .gesture(
                            DragGesture(coordinateSpace: .global)
                                .onChanged { value in
                                    if dragStartWidth == nil {
                                        dragStartWidth = model.inspectorWidth
                                    }
                                    let proposed = (dragStartWidth ?? 460) - value.translation.width
                                    model.inspectorWidth = min(max(proposed, 340), 760)
                                }
                                .onEnded { _ in
                                    dragStartWidth = nil
                                }
                        )
                }

            VStack(spacing: 0) {
                // Top Segmented Tab Bar: Code | Files | Git
                HStack(spacing: 6) {
                    ForEach(InspectorTab.allCases) { tab in
                        let isSelected = model.selectedInspectorTab == tab
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                model.selectedInspectorTab = tab
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 11))
                                Text(tab.rawValue)
                                    .font(ClaudeFonts.sans(12, weight: isSelected ? .medium : .regular))

                                if tab == .git && model.gitSnapshot.hasWorkingChanges {
                                    Circle()
                                        .fill(palette.primary)
                                        .frame(width: 5.5, height: 5.5)
                                }
                            }
                            .foregroundStyle(isSelected ? palette.ink : palette.muted)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isSelected ? palette.composerBg : .clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(isSelected ? palette.hairline : .clear, lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            model.isInspectorVisible = false
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(palette.muted)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Close Inspector (⌘.)")
                }
                .padding(.horizontal, 10)
                .frame(height: 50)
                .background(palette.sidebarBg)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(palette.hairlineSoft).frame(height: 1)
                }

                // Active Inspector View
                switch model.selectedInspectorTab {
                case .code:
                    CodeInspectorView(model: model)
                case .files:
                    ProjectFilesExplorerView(model: model)
                case .git:
                    GitInspectorView(model: model)
                }
            }
            .frame(width: model.inspectorWidth)
            .background(palette.canvas)
        }
    }
}
