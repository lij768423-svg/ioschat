import SwiftUI

/// Drawer content: date-grouped conversation list with swipe / long-press actions,
/// a new-chat button, and a settings entry. Mirrors Hermes's `pages/DrawerPage.ets`
/// "对话" tab + `components/SidePanel.ets`.
struct ConversationListView: View {
    let conversations: [Conversation]
    let currentId: String?
    let isConfigured: Bool

    var onSelect: (String) -> Void
    var onNew: () -> Void
    var onRename: (String, String) -> Void
    var onTogglePin: (String) -> Void
    var onDelete: (String) -> Void
    var onSettings: () -> Void
    var onClose: () -> Void = {}

    @State private var renameTarget: Conversation?
    @State private var renameText: String = ""
    @State private var deleteTarget: Conversation?

    private var groups: [ConversationGroup] {
        ConversationGrouping.buildGroups(conversations)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            if conversations.allSatisfy({ $0.messages.isEmpty }) && conversations.count <= 1 {
                emptyState
            } else {
                List {
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.conversations) { conv in
                                row(conv)
                            }
                        } header: {
                            Text(group.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(nil)
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }

            Divider()
                .padding(.horizontal, 16)
            Button(action: onSettings) {
                HStack(spacing: 12) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 17, weight: .medium))
                        .frame(width: 28, height: 28)
                    Text("设置")
                        .font(.body)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(Color.clear)
        .alert("重命名对话", isPresented: renameBinding) {
            TextField("对话名称", text: $renameText)
            Button("取消", role: .cancel) { renameTarget = nil }
            Button("保存") {
                if let target = renameTarget {
                    onRename(target.id, renameText)
                }
                renameTarget = nil
            }
        }
        .alert("删除对话", isPresented: deleteBinding) {
            Button("取消", role: .cancel) { deleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = deleteTarget { onDelete(target.id) }
                deleteTarget = nil
            }
        } message: {
            Text("删除后无法恢复。")
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭对话列表")

            Text("对话")
                .font(.title3.weight(.semibold))
            Spacer()
            Button(action: onNew) {
                Image(systemName: "square.and.pencil")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("新建对话")
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }

    private func row(_ conv: Conversation) -> some View {
        Button {
            onSelect(conv.id)
        } label: {
            ConversationRow(conversation: conv, isSelected: conv.id == currentId)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deleteTarget = conv
            } label: { Label("删除", systemImage: "trash") }

            Button {
                onTogglePin(conv.id)
            } label: {
                Label(conv.pinned ? "取消置顶" : "置顶", systemImage: conv.pinned ? "pin.slash" : "pin")
            }
            .tint(.gray)

            Button {
                startRename(conv)
            } label: { Label("重命名", systemImage: "pencil") }
            .tint(Color(.systemGray2))
        }
        .contextMenu {
            Button { startRename(conv) } label: { Label("重命名", systemImage: "pencil") }
            Button { onTogglePin(conv.id) } label: {
                Label(conv.pinned ? "取消置顶" : "置顶", systemImage: conv.pinned ? "pin.slash" : "pin")
            }
            Button(role: .destructive) { deleteTarget = conv } label: { Label("删除", systemImage: "trash") }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(isConfigured ? "还没有对话，点击右上角开始" : "尚未配置 API，先去设置")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }

    // MARK: - Helpers

    private func startRename(_ conv: Conversation) {
        renameText = conv.title
        renameTarget = conv
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })
    }
}
