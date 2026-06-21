import SwiftUI

/// Scrollable list of messages, reverse-stacked so newest is at the bottom.
/// Auto-scrolls to bottom when new chunks arrive (only if user was already at bottom).
struct MessageList: View {
    let messages: [Message]
    let isStreaming: Bool
    var onRegenerate: (String) -> Void = { _ in }
    var onContinue: (String) -> Void = { _ in }
    var onEditResend: (String, String) -> Void = { _, _ in }
    var onDelete: (String) -> Void = { _ in }
    var onSuggestion: (String) -> Void = { _ in }

    @State private var stickToBottom = true

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if messages.isEmpty {
                        EmptyState(onSuggestion: onSuggestion)
                            .padding(.top, 80)
                    } else {
                        ForEach(messages, id: \.id) { message in
                            MessageBubble(
                                message: message,
                                onRegenerate: onRegenerate,
                                onContinue: onContinue,
                                onEditResend: onEditResend,
                                onDelete: onDelete
                            )
                            .id(message.id)
                        }
                        // Sentinel for scrolling
                        Color.clear
                            .frame(height: 1)
                            .id("__bottom__")
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: Bool.self) { geo in
                // True when the viewport is within 80pt of the content bottom.
                let distanceFromBottom = geo.contentSize.height
                    - (geo.contentOffset.y + geo.containerSize.height)
                return distanceFromBottom < 80
            } action: { _, nearBottom in
                // Only auto-follow the stream while the user is parked at the bottom.
                stickToBottom = nearBottom
            }
            .onChange(of: messages.count) { _, _ in
                guard isStreaming, stickToBottom else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("__bottom__", anchor: .bottom)
                }
            }
            .onChange(of: messages.last?.content ?? "") { _, newValue in
                guard isStreaming, stickToBottom else { return }
                // Throttle by only scrolling on chunk-end (\n) for very chatty streams
                if newValue.hasSuffix("\n") || newValue.count % 16 == 0 {
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo("__bottom__", anchor: .bottom)
                    }
                }
            }
        }
    }
}
