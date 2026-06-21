import Foundation

/// Events ChatService dispatches to UI consumers.
/// @MainActor bound; UI views observe these via direct closures.
enum ChatEvent: Sendable {
    case conversationsChanged           // new conversation / reordering
    case messageUpdated(conversationId: String, messageId: String)
    case streamingChanged(conversationId: String, isStreaming: Bool)
    case error(message: String)
}