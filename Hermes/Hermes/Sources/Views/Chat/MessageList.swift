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
    @State private var showScrollButton = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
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
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                // Raw distance in points from the viewport bottom to the content
                // bottom. Clamp negatives (rubber-band overscroll) to 0.
                max(0, geo.contentSize.height - (geo.contentOffset.y + geo.containerSize.height))
            } action: { _, distance in
                // Auto-follow the stream only while parked near the tail.
                stickToBottom = distance < 80
                // Hysteresis: the button appears only after the user scrolls up
                // well clear of the tail (>240pt) and hides once they're back
                // within 80pt. The dead band between the two thresholds stops the
                // flapping that made it blink in/out near the bottom.
                let shouldShow: Bool
                if distance > 240 {
                    shouldShow = !messages.isEmpty
                } else if distance < 80 {
                    shouldShow = false
                } else {
                    shouldShow = showScrollButton   // inside dead band: keep as-is
                }
                if shouldShow != showScrollButton {
                    withAnimation(.easeInOut(duration: 0.18)) { showScrollButton = shouldShow }
                }
            }
            .onChange(of: messages.count) { oldCount, newCount in
                if newCount > oldCount {
                    // A local send appends the user turn and assistant stub while the
                    // user may be reading older content. In that case, always jump to
                    // the new turn and resume following the stream.
                    stickToBottom = true
                    withAnimation(.easeInOut(duration: 0.18)) { showScrollButton = false }
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("__bottom__", anchor: .bottom)
                    }
                    DispatchQueue.main.async {
                        proxy.scrollTo("__bottom__", anchor: .bottom)
                    }
                } else if stickToBottom {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("__bottom__", anchor: .bottom)
                    }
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
            .onChange(of: isStreaming) { wasStreaming, streaming in
                guard wasStreaming, !streaming, stickToBottom else { return }
                // When streaming flips to completed, the final message footer/status
                // can change the last bubble's height after the last text chunk. Wait
                // one layout pass, then pin the viewport to the true bottom.
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("__bottom__", anchor: .bottom)
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if showScrollButton {
                    Button {
                        withAnimation(.easeOut(duration: 0.25)) {
                            proxy.scrollTo("__bottom__", anchor: .bottom)
                        }
                        stickToBottom = true
                        withAnimation(.easeInOut(duration: 0.18)) { showScrollButton = false }
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 38, height: 38)
                            .background(.regularMaterial, in: Circle())
                            .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 10)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    .accessibilityLabel("回到底部")
                }
            }
        }
    }
}
