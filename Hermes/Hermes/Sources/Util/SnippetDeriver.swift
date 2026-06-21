import Foundation

enum SnippetDeriver {
    /// Last assistant message, trimmed to 60 chars; falls back to last user message;
    /// empty string if no messages at all.
    static func derive(from messages: [Message]) -> String {
        guard !messages.isEmpty else { return "" }

        let last = messages.last { $0.role == .assistant }
            ?? messages.last
        guard let m = last else { return "" }

        let cleaned = m.content
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count <= 60 { return cleaned }
        return String(cleaned.prefix(60)) + "…"
    }
}
