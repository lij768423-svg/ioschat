import SwiftUI

/// A single conversation row in the drawer. Mirrors Hermes's `components/ConversationItem.ets`:
/// optional status dot + title (1 line) + snippet (1 line), with a selected highlight.
struct ConversationRow: View {
    let conversation: Conversation
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if let dot = statusDotColor {
                        Circle()
                            .fill(dot)
                            .frame(width: 6, height: 6)
                    }
                    Text(conversation.title.isEmpty ? "新对话" : conversation.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if conversation.pinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                let snippet = SnippetDeriver.derive(from: conversation.messages)
                if !snippet.isEmpty {
                    Text(snippet)
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? Color.primary.opacity(0.10) : Color.clear)
        )
        .contentShape(Rectangle())
    }

    /// Status dot from the latest non-system message: failed → red, stopped → gray,
    /// active phase (searching/tool_calling/composing) → orange. Otherwise no dot.
    private var statusDotColor: Color? {
        for message in conversation.messages.reversed() {
            if message.role == .system { continue }
            switch message.status {
            case .failed: return .red
            case .stopped: return .gray
            default: break
            }
            if let phase = message.phase,
               ["searching", "tool_calling", "composing"].contains(phase) {
                return .gray
            }
            return nil
        }
        return nil
    }
}
