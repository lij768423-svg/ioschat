import SwiftUI

/// Top bar with hamburger, title, new-chat, overflow menu.
struct ChatTopBar: View {
    let title: String
    var subtitle: String? = nil
    let onMenu: () -> Void
    let onSettings: () -> Void
    let onNewChat: () -> Void
    var onDeleteCurrent: () -> Void = {}
    var onClearAll: () -> Void = {}
    var onSetColorMode: (ColorMode) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 10) {
            glassButton("line.3.horizontal", label: "打开对话列表", action: onMenu)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.headline.weight(.semibold))
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .padding(.leading, 4)

            Spacer()

            glassButton("square.and.pencil", label: "新建对话", action: onNewChat)
            overflowMenu
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
    }

    private var overflowMenu: some View {
        Menu {
            Button { onSettings() } label: { Label("设置", systemImage: "gearshape") }
            Section("外观") {
                Button { onSetColorMode(.system) } label: { Label("跟随系统", systemImage: "circle.lefthalf.filled") }
                Button { onSetColorMode(.light) } label: { Label("浅色", systemImage: "sun.max") }
                Button { onSetColorMode(.dark) } label: { Label("深色", systemImage: "moon") }
            }
            Section {
                Button(role: .destructive) { onDeleteCurrent() } label: { Label("删除当前对话", systemImage: "trash") }
                Button(role: .destructive) { onClearAll() } label: { Label("清空所有对话", systemImage: "trash.slash") }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 40, height: 40)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .hermesGlassInteractive()
        .clipShape(Circle())
        .accessibilityLabel("更多")
    }

    private func glassButton(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 40, height: 40)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .hermesGlassInteractive()
        .clipShape(Circle())
        .accessibilityLabel(label)
    }
}
