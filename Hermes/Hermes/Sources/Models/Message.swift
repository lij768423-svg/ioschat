import Foundation

// MARK: - ChatRole

enum ChatRole: String, Codable, Sendable {
    case system
    case user
    case assistant
}

// MARK: - MessageStatus

/// Stage 2 hook: full enum so future features (5 reply modes, code highlighting, etc.)
/// don't require a data migration.
enum MessageStatus: String, Codable, Sendable {
    case pending
    case thinking
    case streaming
    case completed
    case stopped
    case failed
}

// MARK: - Message

@Observable
final class Message: Identifiable, @unchecked Sendable {
    let id: String
    var role: ChatRole
    var content: String
    var status: MessageStatus
    /// Stage 2 hook: hermes.phase comes through SSE; reserved even if MVP never sees it.
    var phase: String?
    var citations: [Citation]
    var images: [HermesImageItem]
    var attachments: [Attachment]
    var createdAt: Date

    /// Whether this message is the in-flight one receiving chunks.
    var isStreaming: Bool { status == .streaming || status == .thinking }

    /// Whether "继续生成" applies: a stopped/failed assistant reply that already has content.
    /// (Empty failures can only be retried.) Mirrors Hermes's `Message.isResumable()`.
    var isResumable: Bool {
        (status == .stopped || status == .failed) && !content.isEmpty
    }

    init(
        role: ChatRole,
        content: String = "",
        status: MessageStatus = .pending,
        phase: String? = nil,
        citations: [Citation] = [],
        images: [HermesImageItem] = [],
        attachments: [Attachment] = [],
        createdAt: Date = .init(),
        id: String? = nil
    ) {
        self.id = id ?? HermesID.newMessageId()
        self.role = role
        self.content = content
        self.status = status
        self.phase = phase
        self.citations = citations
        self.images = images
        self.attachments = attachments
        self.createdAt = createdAt
    }
}
