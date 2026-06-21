import Foundation

/// Picks which messages to send as history for a given conversation.
/// Mirrors Hermes's `HistoryBuilder.ets:19-80`: drop trailing empty/error messages,
/// optionally drop the last half-assistant for a "continue" flow (Stage 2).
enum HistoryBuilder {
    /// The standard history to send for a new reply. Empty user messages and errored
    /// messages are removed.
    static func buildHistory(from messages: [Message]) -> [Message] {
        messages.filter { m in
            // A user message may still be `.pending` while its assistant reply is
            // being opened. Keep it; only assistant in-flight stubs are excluded.
            if m.status == .failed { return false }
            if m.role == .assistant &&
                (m.status == .streaming || m.status == .thinking || m.status == .pending) {
                return false
            }
            // Drop empty assistant replies (a stub for an in-flight message)
            if m.role == .assistant && m.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return false
            }
            return true
        }
    }

    /// Drop the trailing half-reply so the model can continue. Used by Stage 2 regenerate flow.
    static func planContinueHistory(_ messages: [Message]) -> [Message] {
        var result = buildHistory(from: messages)
        // Drop trailing assistant messages (a regenerate erases the previous reply).
        while let last = result.last, last.role == .assistant {
            result.removeLast()
        }
        return result
    }
}
