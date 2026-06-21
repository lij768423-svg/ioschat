import SwiftUI

/// Main chat screen. Wires the top bar, message list, and input bar together
/// and listens to ChatService events.
struct ChatScreen: View {
    @Environment(AppConfig.self) private var config
    @Environment(ThemeStore.self) private var themeStore

    @State private var draftText: String = ""
    @State private var draftAttachments: [Attachment] = []
    @State private var showSettings = false
    @State private var showDrawer = false
    @State private var conversationSnapshot: [Conversation] = []
    @State private var currentConvId: String?
    @State private var isStreaming = false
    @State private var versionTick: Int = 0   // forces re-read on event
    @State private var restoringDraft = false
    @State private var showClearAllConfirm = false

    private let chatService = ChatService.shared

    var body: some View {
        SideDrawer(isOpen: $showDrawer) {
            ConversationListView(
                conversations: conversationSnapshot,
                currentId: currentConvId,
                isConfigured: isConfigured,
                onSelect: { id in
                    Task { await chatService.setCurrent(id) }
                    closeDrawer()
                },
                onNew: {
                    Task { await chatService.newConversation() }
                    closeDrawer()
                },
                onRename: { id, title in Task { await chatService.renameConversation(id, title: title) } },
                onTogglePin: { id in Task { await chatService.togglePin(id) } },
                onDelete: { id in Task { await chatService.deleteConversation(id) } },
                onSettings: {
                    closeDrawer()
                    showSettings = true
                },
                onClose: { closeDrawer() }
            )
        } content: {
            chatContent
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .confirmationDialog("清空所有对话？", isPresented: $showClearAllConfirm, titleVisibility: .visible) {
            Button("清空全部", role: .destructive) { Task { await chatService.clearAll() } }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将删除全部会话记录，此操作不可撤销。")
        }
        .task {
            await chatService.setEventHandler { _ in
                Task { @MainActor in
                    versionTick &+= 1
                    await refreshState()
                }
            }
            await refreshState()
        }
        .onChange(of: versionTick) { _, _ in
            // tick fires; refreshState is called by the event handler itself.
        }
        .onChange(of: draftText) { _, _ in saveDraft() }
        .onChange(of: draftAttachments) { _, _ in saveDraft() }
        .onChange(of: currentConvId) { _, newID in Task { await restoreDraft(for: newID) } }
    }

    private var chatContent: some View {
        Group {
            if let current = currentConversation {
                MessageList(
                    messages: current.messages,
                    isStreaming: isStreaming,
                    onRegenerate: { id in Task { await chatService.regenerate(messageId: id) } },
                    onContinue: { id in Task { await chatService.continueGenerate(messageId: id) } },
                    onEditResend: { id, text in Task { await chatService.editAndResend(messageId: id, newText: text) } },
                    onDelete: { id in Task { await chatService.deleteMessage(id) } },
                    onSuggestion: { text in draftText = text }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .top, spacing: 0) {
                    ChatTopBar(
                        title: current.title,
                        subtitle: isConfigured ? current.model : "待连接",
                        onMenu: { withAnimation(.easeInOut(duration: 0.25)) { showDrawer = true } },
                        onSettings: { showSettings = true },
                        onNewChat: { Task { await chatService.newConversation() } },
                        onDeleteCurrent: {
                            if let id = currentConvId { Task { await chatService.deleteConversation(id) } }
                        },
                        onClearAll: { showClearAllConfirm = true },
                        onSetColorMode: { themeStore.update(mode: $0) }
                    )
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 0) {
                        if !isConfigured {
                            UnconfiguredBanner(
                                message: "尚未配置 API",
                                actionTitle: "去设置",
                                action: { showSettings = true }
                            )
                        }
                        InputBar(
                            text: $draftText,
                            attachments: $draftAttachments,
                            isStreaming: isStreaming,
                            onSend: { text, attachments in
                                Task { await chatService.sendMessage(text, attachments: attachments) }
                                if let id = currentConvId { Task { await DraftStore.shared.clear(id) } }
                            },
                            onCancel: {
                                Task { await chatService.cancelStream() }
                            }
                        )
                    }
                }
            } else {
                ProgressView()
                    .frame(maxHeight: .infinity)
            }
        }
        .background(Color(.systemBackground))
    }

    private func closeDrawer() {
        withAnimation(.easeInOut(duration: 0.25)) { showDrawer = false }
    }

    // MARK: - Derived state

    private var currentConversation: Conversation? {
        guard let id = currentConvId else { return conversationSnapshot.last }
        return conversationSnapshot.first(where: { $0.id == id }) ?? conversationSnapshot.last
    }

    private var isConfigured: Bool {
        !config.baseURL.isEmpty && !config.model.isEmpty
    }

    @MainActor
    private func refreshState() async {
        conversationSnapshot = await chatService.currentConversations()
        currentConvId = await chatService.currentConversationIdValue()
        isStreaming = await chatService.isStreamingNow()
    }

    private func saveDraft() {
        guard !restoringDraft, let id = currentConvId else { return }
        let draft = ConversationDraft(text: draftText, attachments: draftAttachments)
        Task { await DraftStore.shared.update(draft, for: id) }
    }

    @MainActor
    private func restoreDraft(for id: String?) async {
        guard let id else { return }
        restoringDraft = true
        let draft = await DraftStore.shared.draft(for: id)
        draftText = draft.text
        draftAttachments = draft.attachments
        restoringDraft = false
    }
}
