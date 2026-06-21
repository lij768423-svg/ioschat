import Foundation

@Observable
final class Conversation: Identifiable, @unchecked Sendable {
    let id: String
    var title: String
    var model: String
    var systemPrompt: String
    var messages: [Message]
    var createdAt: Date
    var updatedAt: Date
    /// Stage 2 hook: pinned conversations in the drawer.
    var pinned: Bool
    /// Stage 2 hook: distinguishes auto-derived vs user-typed title.
    var autoTitleGenerated: Bool
    /// Stage 2 hook: controls which Message currently receives streamed chunks
    /// (avoids stale-stream races when user spams send during streaming).
    var streamingMessageId: String?

    init(
        title: String = "新对话",
        model: String,
        systemPrompt: String = "",
        messages: [Message] = [],
        createdAt: Date = .init(),
        updatedAt: Date = .init(),
        pinned: Bool = false,
        autoTitleGenerated: Bool = false,
        streamingMessageId: String? = nil,
        id: String? = nil
    ) {
        self.id = id ?? HermesID.newConversationId()
        self.title = title
        self.model = model
        self.systemPrompt = systemPrompt
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.pinned = pinned
        self.autoTitleGenerated = autoTitleGenerated
        self.streamingMessageId = streamingMessageId
    }

    /// A 60-char preview derived from the last assistant message (or user if no assistant yet).
    var snippet: String {
        SnippetDeriver.derive(from: messages)
    }
}
