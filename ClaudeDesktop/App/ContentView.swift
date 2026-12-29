import SwiftUI
import AppKit

struct ContentView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if model.isSidebarVisible {
                    ClaudeSidebarView(model: model)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }

                VStack(spacing: 0) {
                    ClaudeHeaderBar(model: model)

                    HStack(spacing: 0) {
                        ConversationStageView(model: model)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if model.isInspectorVisible {
                            RightInspectorContainerView(model: model)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                }
            }
            .ignoresSafeArea(.container, edges: .top)
            .background(palette.canvas)
            .background(
                WindowConfigurator(
                    backgroundColor: NSColor(hex: "#FAF9F5")
                )
            )

            // Floating Side Chat Drawer (Cmd + ;)
            if model.isSideChatOpen {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        SideChatDrawerView(model: model)
                            .padding(.trailing, model.isInspectorVisible ? model.inspectorWidth + 18 : 18)
                            .padding(.bottom, 22)
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Command Palette Modal (Cmd + K)
            if model.isCommandPaletteOpen {
                CommandPaletteView(model: model)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .preferredColorScheme(model.preferredColorScheme)
        .sheet(isPresented: $model.isSettingsOpen) {
            ClaudeSettingsSheet(model: model)
                .preferredColorScheme(model.preferredColorScheme)
        }
        .onExitCommand {
            if model.isCommandPaletteOpen {
                model.isCommandPaletteOpen = false
            } else if model.isSideChatOpen {
                model.isSideChatOpen = false
            } else if model.isGenerating {
                model.stopSimulation()
            }
        }
    }
}
