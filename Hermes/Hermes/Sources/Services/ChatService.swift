import Foundation

/// Pluggable API surface so the service can be tested without hitting the network.
protocol LLMStreaming: Sendable {
    func streamChat(
        config: AppConfig,
        apiKey: String?,
        history: [Message]
    ) throws -> AsyncThrowingStream<SseEvent, Error>
}

extension ApiClient: LLMStreaming {}

/// Pluggable persistence so tests can use an in-memory implementation.
protocol ConversationPersisting: Sendable {
    func loadConversations() async -> [PersistedConversation]
    func saveConversations(_ list: [PersistedConversation]) async
    func loadConfig() async -> PersistedAppConfig
    func saveConfig(_ config: PersistedAppConfig) async
    /// Immediate write bypassing any debounce. Defaults to the debounced path so
    /// test doubles need not implement it.
    func saveConversationsNow(_ list: [PersistedConversation]) async
}

extension ConversationPersisting {
    func saveConversationsNow(_ list: [PersistedConversation]) async {
        await saveConversations(list)
    }
}

extension PersistenceStore: ConversationPersisting {}

/// Single source of truth for the chat experience.
/// - `actor` (not @MainActor) so IO and parsing don't block UI.
/// - UI subscribes via `onEvent` (must be called on MainActor).
/// - All mutations are funneled through this service; views never write to
///   `Conversation` / `Message` directly.
actor ChatService {
    @MainActor static let shared = ChatService()

    // MARK: - State

    private var conversations: [Conversation] = []
    private var currentConversationId: String?
    private var activeStreamTask: Task<Void, Never>?
    private var activeStreamConversationId: String?
    private var activeStreamMessageId: String?

    // MARK: - Dependencies (overridable for tests)

    private let api: LLMStreaming
    private let persistence: ConversationPersisting
    private let apiKeyProvider: @Sendable () -> String?

    private var onEvent: (@MainActor @Sendable (ChatEvent) -> Void)?

    // MARK: - Init

    init(
        api: LLMStreaming = ApiClient(),
        persistence: ConversationPersisting = PersistenceStore.shared,
        apiKeyProvider: @escaping @Sendable () -> String? = { KeychainStore.read() }
    ) {
        self.api = api
        self.persistence = persistence
        self.apiKeyProvider = apiKeyProvider
    }

    // MARK: - Lifecycle

    /// Load persisted state. Call once on app start.
    func bootstrap() async {
        let cfg = (await persistence.loadConfig()).revive()
        let list = await persistence.loadConversations()
        self.conversations = list.map { $0.revive() }
        if self.conversations.isEmpty {
            // Create one blank conversation so the UI has something to show.
            let blank = Conversation(
                title: "新对话",
                model: cfg.model
            )
            self.conversations = [blank]
            self.currentConversationId = blank.id
        } else {
            self.currentConversationId = self.conversations.last?.id
        }
        await emitOnMain(.conversationsChanged)
    }

    // MARK: - Public read API (UI calls these from MainActor)

    func currentConversations() -> [Conversation] { conversations }

    func currentConversationIdValue() -> String? { currentConversationId }

    func isStreamingNow() -> Bool { activeStreamTask != nil }

    func setEventHandler(_ handler: @escaping @MainActor @Sendable (ChatEvent) -> Void) {
        self.onEvent = handler
    }

    // MARK: - Conversation management

    /// Create a fresh empty conversation and make it current.
    func newConversation() async {
        let cfg = (await persistence.loadConfig()).revive()
        let conv = Conversation(title: "新对话", model: cfg.model)
        conversations.append(conv)
        currentConversationId = conv.id
        await emitOnMain(.conversationsChanged)
        await saveConversationsDebounced()
    }

    /// Wipe everything and create a single fresh conversation.
    func clearAll() async {
        activeStreamTask?.cancel()
        activeStreamTask = nil
        await BackgroundExecutionService.shared.end()
        activeStreamConversationId = nil
        activeStreamMessageId = nil
        conversations.removeAll()
        let cfg = (await persistence.loadConfig()).revive()
        let blank = Conversation(title: "新对话", model: cfg.model)
        conversations.append(blank)
        currentConversationId = blank.id
        await emitOnMain(.conversationsChanged)
        await saveConversationsDebounced()
    }

    /// Switch to an existing conversation. Streaming in the previous one (if any) is NOT cancelled.
    func setCurrent(_ conversationId: String) async {
        guard conversations.contains(where: { $0.id == conversationId }) else { return }
        currentConversationId = conversationId
        await emitOnMain(.conversationsChanged)
    }

    /// Rename a conversation. Marks the title as user-set so auto-titling won't overwrite it.
    func renameConversation(_ conversationId: String, title: String) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = conversations.firstIndex(where: { $0.id == conversationId })
        else { return }
        conversations[idx].title = trimmed
        conversations[idx].autoTitleGenerated = true
        conversations[idx].updatedAt = Date()
        await emitOnMain(.conversationsChanged)
        await saveConversationsDebounced()
    }

    /// Toggle the pinned flag (pinned conversations float to the top of the drawer).
    func togglePin(_ conversationId: String) async {
        guard let idx = conversations.firstIndex(where: { $0.id == conversationId }) else { return }
        conversations[idx].pinned.toggle()
        await emitOnMain(.conversationsChanged)
        await saveConversationsDebounced()
    }

    /// Delete a conversation. Cancels its stream if active; recreates a blank one when the last is removed.
    func deleteConversation(_ conversationId: String) async {
        guard let idx = conversations.firstIndex(where: { $0.id == conversationId }) else { return }
        if activeStreamConversationId == conversationId {
            activeStreamTask?.cancel()
            activeStreamTask = nil
            activeStreamConversationId = nil
            activeStreamMessageId = nil
        }
        let wasCurrent = (currentConversationId == conversationId)
        conversations.remove(at: idx)
        if conversations.isEmpty {
            let cfg = (await persistence.loadConfig()).revive()
            let blank = Conversation(title: "新对话", model: cfg.model)
            conversations.append(blank)
            currentConversationId = blank.id
        } else if wasCurrent {
            currentConversationId = conversations.last?.id
        }
        await emitOnMain(.conversationsChanged)
        await saveConversationsDebounced()
    }

    // MARK: - Send / cancel / regenerate

    func sendMessage(_ text: String, attachments: [Attachment] = []) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty else { return }

        // Ensure there is a current conversation.
        if currentConversationId == nil || !(conversations.contains { $0.id == currentConversationId }) {
            await newConversation()
        }
        guard let convId = currentConversationId,
              let convIndex = conversations.firstIndex(where: { $0.id == convId })
        else { return }
        let cfg = (await persistence.loadConfig()).revive()

        // 1. Append user message.
        let userMessage = Message(role: .user, content: trimmed, status: .completed, attachments: attachments)
        conversations[convIndex].messages.append(userMessage)
        conversations[convIndex].updatedAt = Date()
        if !conversations[convIndex].autoTitleGenerated, convIndex == 0 || conversations[convIndex].title == "新对话" {
            conversations[convIndex].title = TitleDeriver.derive(from: trimmed.isEmpty ? "图片" : trimmed)
            conversations[convIndex].autoTitleGenerated = true
        }

        // 2. Append stub assistant message.
        let stub = Message(role: .assistant, content: "", status: .streaming)
        conversations[convIndex].messages.append(stub)
        conversations[convIndex].streamingMessageId = stub.id

        await emitOnMain(.conversationsChanged)
        await emitOnMain(.streamingChanged(conversationId: convId, isStreaming: true))
        await saveConversationsDebounced()

        // 3. Start stream.
        await startStream(
            convId: convId,
            messageId: stub.id,
            config: cfg
        )
    }

    func cancelStream() async {
        // Capture the IDs we're about to cancel so the eventual finalize() doesn't
        // race us and write a different status.
        let targetConvId = activeStreamConversationId
        let targetMsgId = activeStreamMessageId
        activeStreamTask?.cancel()
        activeStreamTask = nil
        guard let convId = targetConvId,
              let msgId = targetMsgId,
              let convIndex = conversations.firstIndex(where: { $0.id == convId }),
              let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == msgId })
        else { return }

        let msg = conversations[convIndex].messages[msgIndex]
        if msg.content.isEmpty {
            conversations[convIndex].messages[msgIndex].content = "（已停止生成）"
        }
        conversations[convIndex].messages[msgIndex].status = .stopped
        conversations[convIndex].streamingMessageId = nil
        activeStreamConversationId = nil
        activeStreamMessageId = nil
        await emitOnMain(.messageUpdated(conversationId: convId, messageId: msgId))
        await emitOnMain(.streamingChanged(conversationId: convId, isStreaming: false))
        await saveConversationsDebounced()
    }

    /// Re-run the last assistant reply by truncating it and starting a new stream.
    func regenerate(messageId: String) async {
        guard let convId = currentConversationId,
              let convIndex = conversations.firstIndex(where: { $0.id == convId }),
              let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId })
        else { return }
        // Truncate from this message onward.
        conversations[convIndex].messages = Array(conversations[convIndex].messages[..<msgIndex])
        // Append a fresh stub.
        let stub = Message(role: .assistant, content: "", status: .streaming)
        conversations[convIndex].messages.append(stub)
        conversations[convIndex].streamingMessageId = stub.id

        let cfg = (await persistence.loadConfig()).revive()
        await emitOnMain(.conversationsChanged)
        await emitOnMain(.streamingChanged(conversationId: convId, isStreaming: true))
        await saveConversationsDebounced()
        await startStream(convId: convId, messageId: stub.id, config: cfg)
    }

    /// Edit a previous user message and re-run from there. Truncates everything after
    /// the user message, replaces its text, and streams a fresh reply.
    func editAndResend(messageId: String, newText: String) async {
        guard activeStreamTask == nil else { return }
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let convIndex = conversations.firstIndex(where: { conv in
                  conv.messages.contains { $0.id == messageId && $0.role == .user }
              }),
              let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId })
        else { return }
        let convId = conversations[convIndex].id
        conversations[convIndex].messages = Array(conversations[convIndex].messages[...msgIndex])
        conversations[convIndex].messages[msgIndex].content = trimmed
        conversations[convIndex].messages[msgIndex].status = .completed
        conversations[convIndex].updatedAt = Date()

        let stub = Message(role: .assistant, content: "", status: .streaming)
        conversations[convIndex].messages.append(stub)
        conversations[convIndex].streamingMessageId = stub.id

        let cfg = (await persistence.loadConfig()).revive()
        currentConversationId = convId
        await emitOnMain(.conversationsChanged)
        await emitOnMain(.streamingChanged(conversationId: convId, isStreaming: true))
        await saveConversationsDebounced()
        await startStream(convId: convId, messageId: stub.id, config: cfg)
    }

    /// Continue a stopped/failed assistant reply that already has content. The half reply
    /// is left untouched; a synthetic "continue" instruction is sent and a fresh assistant
    /// message receives the continuation. The instruction is NOT persisted.
    func continueGenerate(messageId: String) async {
        guard activeStreamTask == nil else { return }
        guard let convIndex = conversations.firstIndex(where: { conv in
                  conv.messages.contains { $0.id == messageId && $0.role == .assistant }
              }),
              let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId }),
              !conversations[convIndex].messages[msgIndex].content.isEmpty
        else { return }
        let convId = conversations[convIndex].id

        let prefix = Array(conversations[convIndex].messages[..<msgIndex])
        var history = HistoryBuilder.buildHistory(from: prefix)
        let half = conversations[convIndex].messages[msgIndex]
        history.append(Message(role: .assistant, content: half.content, status: .completed))
        history.append(Message(role: .user, content: "请从上一段结尾继续，不要重复"))

        let stub = Message(role: .assistant, content: "", status: .streaming)
        conversations[convIndex].messages.append(stub)
        conversations[convIndex].streamingMessageId = stub.id

        let cfg = (await persistence.loadConfig()).revive()
        currentConversationId = convId
        await emitOnMain(.conversationsChanged)
        await emitOnMain(.streamingChanged(conversationId: convId, isStreaming: true))
        await saveConversationsDebounced()
        await startStream(convId: convId, messageId: stub.id, config: cfg, explicitHistory: history)
    }

    /// Retry the last assistant reply if it ended in failure.
    func retryLast() async {
        guard let convId = currentConversationId,
              let convIndex = conversations.firstIndex(where: { $0.id == convId }),
              let last = conversations[convIndex].messages.last,
              last.role == .assistant, last.status == .failed
        else { return }
        await regenerate(messageId: last.id)
    }

    /// Delete a single message from its conversation.
    func deleteMessage(_ messageId: String) async {
        guard let convIndex = conversations.firstIndex(where: { conv in
            conv.messages.contains { $0.id == messageId }
        }) else { return }
        conversations[convIndex].messages.removeAll { $0.id == messageId }
        await emitOnMain(.conversationsChanged)
        await saveConversationsDebounced()
    }

    // MARK: - Stream internals

    private func startStream(
        convId: String,
        messageId: String,
        config: AppConfig,
        explicitHistory: [Message]? = nil
    ) async {
        // Cancel any previous stream.
        activeStreamTask?.cancel()

        let history: [Message] = explicitHistory ?? {
            guard let convIndex = conversations.firstIndex(where: { $0.id == convId }) else { return [] }
            let all = conversations[convIndex].messages
            // History = everything except the current stub we're about to fill.
            let filtered = all.filter { $0.id != messageId }
            return HistoryBuilder.buildHistory(from: filtered)
        }()

        let stream: AsyncThrowingStream<SseEvent, Error>
        do {
            stream = try api.streamChat(
                config: config,
                apiKey: apiKeyProvider(),
                history: history
            )
        } catch {
            await failMessage(convId: convId, messageId: messageId, reason: error.localizedDescription)
            return
        }

        activeStreamConversationId = convId
        activeStreamMessageId = messageId
        await BackgroundExecutionService.shared.begin()

        let task = Task { [weak self] in
            guard let self else { return }
            do {
                for try await event in stream {
                    if Task.isCancelled { break }
                    await self.handle(event: event, convId: convId, messageId: messageId)
                }
                await self.finalizeStream(convId: convId, messageId: messageId, status: .completed)
            } catch is CancellationError {
                await self.finalizeStream(convId: convId, messageId: messageId, status: .stopped)
            } catch {
                await self.failMessage(convId: convId, messageId: messageId, reason: error.localizedDescription)
            }
        }
        activeStreamTask = task
    }

    private func handle(event: SseEvent, convId: String, messageId: String) async {
        // If the stream was meant for a different message (rare race), drop.
        guard activeStreamMessageId == messageId else { return }
        switch event {
        case .chunk(let s):
            guard let convIndex = conversations.firstIndex(where: { $0.id == convId }),
                  let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId })
            else { return }
            conversations[convIndex].messages[msgIndex].content += s
            await emitOnMain(.messageUpdated(conversationId: convId, messageId: messageId))
            await saveConversationsDebounced()
        case .done:
            // The Task loop will call finalizeStream; do nothing here.
            break
        case .phase(let phase):
            // Surface the streaming phase (思考/检索/生成图片…) on the message so the
            // status banner can show it. No longer dropped.
            guard let convIndex = conversations.firstIndex(where: { $0.id == convId }),
                  let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId })
            else { return }
            conversations[convIndex].messages[msgIndex].phase = phase
            await emitOnMain(.messageUpdated(conversationId: convId, messageId: messageId))
        case .image(let image):
            guard let convIndex = conversations.firstIndex(where: { $0.id == convId }),
                  let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId })
            else { return }
            conversations[convIndex].messages[msgIndex].images.append(image)
            await emitOnMain(.messageUpdated(conversationId: convId, messageId: messageId))
            await saveConversationsDebounced()
        case .citation(let citation):
            guard let convIndex = conversations.firstIndex(where: { $0.id == convId }),
                  let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId })
            else { return }
            if !conversations[convIndex].messages[msgIndex].citations.contains(citation) {
                conversations[convIndex].messages[msgIndex].citations.append(citation)
            }
            await emitOnMain(.messageUpdated(conversationId: convId, messageId: messageId))
            await saveConversationsDebounced()
        }
    }

    private func finalizeStream(convId: String, messageId: String, status: MessageStatus) async {
        // Only finalize if this is still THE active stream. If a newer stream (or
        // an explicit cancel) has taken over, leave the message status alone.
        guard activeStreamMessageId == messageId else { return }
        await BackgroundExecutionService.shared.end()
        guard let convIndex = conversations.firstIndex(where: { $0.id == convId }),
              let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId })
        else { return }
        conversations[convIndex].messages[msgIndex].status = status
        conversations[convIndex].streamingMessageId = nil
        activeStreamTask = nil
        activeStreamConversationId = nil
        activeStreamMessageId = nil
        await emitOnMain(.messageUpdated(conversationId: convId, messageId: messageId))
        await emitOnMain(.streamingChanged(conversationId: convId, isStreaming: false))
        await saveConversationsDebounced()
        let preview = conversations[convIndex].messages[msgIndex].content
        await NotificationService.shared.notifyReply(preview, failed: status == .failed)
    }

    private func failMessage(convId: String, messageId: String, reason: String) async {
        guard activeStreamMessageId == messageId else { return }
        await BackgroundExecutionService.shared.end()
        guard let convIndex = conversations.firstIndex(where: { $0.id == convId }),
              let msgIndex = conversations[convIndex].messages.firstIndex(where: { $0.id == messageId })
        else { return }
        conversations[convIndex].messages[msgIndex].status = .failed
        conversations[convIndex].messages[msgIndex].content = "（生成失败：\(reason)）"
        conversations[convIndex].streamingMessageId = nil
        activeStreamTask = nil
        activeStreamConversationId = nil
        activeStreamMessageId = nil
        await emitOnMain(.messageUpdated(conversationId: convId, messageId: messageId))
        await emitOnMain(.streamingChanged(conversationId: convId, isStreaming: false))
        await emitOnMain(.error(message: reason))
        await saveConversationsDebounced()
        await NotificationService.shared.notifyReply(reason, failed: true)
    }

    // MARK: - Persistence bridge

    private var pendingSaveTask: Task<Void, Never>?

    /// Debounced save (≈300ms) so we don't write to disk on every chunk.
    private func saveConversationsDebounced() async {
        pendingSaveTask?.cancel()
        let snapshot = conversations.map(PersistedConversation.from)
        pendingSaveTask = Task { [persistence] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            await persistence.saveConversations(snapshot)
        }
    }

    /// Flush pending state to disk immediately. Call on app background / termination
    /// so an interrupted debounce window doesn't lose the latest messages.
    func flushNow() async {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        let snapshot = conversations.map(PersistedConversation.from)
        await persistence.saveConversationsNow(snapshot)
    }

    // MARK: - Event dispatch

    private func emitOnMain(_ event: ChatEvent) async {
        guard let handler = onEvent else { return }
        await MainActor.run { handler(event) }
    }
}
