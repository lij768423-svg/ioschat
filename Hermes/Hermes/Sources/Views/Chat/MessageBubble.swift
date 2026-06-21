import SwiftUI

/// Renders one message — user bubble or assistant markdown.
struct MessageBubble: View {
    @Environment(AppConfig.self) private var config
    let message: Message
    var onRegenerate: (String) -> Void = { _ in }
    var onContinue: (String) -> Void = { _ in }
    var onEditResend: (String, String) -> Void = { _, _ in }
    var onDelete: (String) -> Void = { _ in }

    @State private var showActions = false
    @State private var showEditSheet = false
    @State private var editText = ""
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if message.role == .user {
                Spacer(minLength: 64)
                userColumn
            } else {
                assistantColumn
                Spacer(minLength: 18)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 7)
        .sheet(isPresented: $showEditSheet) {
            EditMessageSheet(text: $editText) { newText in
                onEditResend(message.id, newText)
                showActions = false
            }
        }
    }

    // MARK: - User

    private var userColumn: some View {
        VStack(alignment: .trailing, spacing: 7) {
            if !message.attachments.isEmpty { attachmentStrip }
            if !message.images.isEmpty {
                ForEach(message.images, id: \.url) { MessageImageView(source: $0.url, alt: $0.alt) }
            }
            if !message.content.isEmpty {
                bubbleBody
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(HermesTheme.system.palette.userBubble)
                    .foregroundStyle(HermesTheme.system.palette.onUserBubble)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            statusLine
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    // MARK: - Assistant

    private var assistantColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            assistantCard
                .onTapGesture {
                    guard !message.isStreaming else { return }
                    withAnimation(.easeInOut(duration: 0.15)) { showActions.toggle() }
                }

            if showActions && !message.isStreaming {
                MessageActionsBar(
                    message: message,
                    onCopy: copyMessage,
                    onRegenerate: { onRegenerate(message.id) },
                    onContinue: { onContinue(message.id) },
                    onEditResend: {
                        editText = message.content
                        showEditSheet = true
                    },
                    onDelete: { onDelete(message.id) }
                )
                .padding(.leading, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var assistantCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            assistantHeader

            if !message.attachments.isEmpty { attachmentStrip }
            if !message.images.isEmpty {
                ForEach(message.images, id: \.url) { MessageImageView(source: $0.url, alt: $0.alt) }
            }

            if message.isStreaming, let phase = message.phase { StatusBanner(phase: phase) }

            if !message.content.isEmpty || (message.isStreaming && message.phase == nil) {
                bubbleBody
            }

            if !message.citations.isEmpty { CitationsBlockView(citations: message.citations) }

            statusLine

            if !message.isStreaming && !message.content.isEmpty { timestampRow }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(HermesTheme.system.palette.assistantBubbleBorder, lineWidth: 0.5)
        }
    }

    private var cardFill: Color {
        message.status == .failed
            ? Color.red.opacity(0.06)
            : HermesTheme.system.palette.assistantBubble
    }

    private var timestampRow: some View {
        HStack(spacing: 0) {
            Text(DateFormat.messageTime(message.createdAt))
                .font(.caption)
                .foregroundStyle(.tertiary)
            Spacer()
            Button(action: copyMessage) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(copied ? HermesTheme.system.palette.accent : Color(.tertiaryLabel))
                    .frame(width: 28, height: 28)
                    .background(
                        copied ? HermesTheme.system.palette.accentSoft : Color(.tertiarySystemFill),
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }

    private func copyMessage() {
        UIPasteboard.general.string = message.content
        withAnimation(.easeInOut(duration: 0.15)) { copied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeInOut(duration: 0.2)) { copied = false }
        }
    }

    private var assistantHeader: some View {
        HStack(spacing: 8) {
            HermesAvatar(size: 22)
            Text("Hermes")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    private var attachmentStrip: some View {
        HStack(spacing: 6) {
            ForEach(message.attachments) { item in
                if item.type == .image, !item.base64.isEmpty {
                    MessageImageView(source: "data:\(item.mimeType);base64,\(item.base64)", alt: item.fileName)
                } else {
                    Label(item.fileName, systemImage: "doc").font(.caption).padding(8)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    @ViewBuilder
    private var bubbleBody: some View {
        if message.role == .assistant {
            if message.content.isEmpty && message.isStreaming {
                AnimatedDots()
                    .padding(.vertical, 3)
            } else if config.renderMarkdown {
                MarkdownView(source: message.content)
            } else {
                Text(message.content).textSelection(.enabled)
            }
        } else {
            Text(message.content)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if message.status == .failed {
            Text("生成失败")
                .font(.caption2)
                .foregroundStyle(.red)
        } else if message.status == .stopped {
            Text("已停止")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

/// Sheet for editing a user message before resending.
private struct EditMessageSheet: View {
    @Binding var text: String
    var onResend: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                TextEditor(text: $text)
                    .frame(minHeight: 120)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
                    .padding()
                Spacer()
            }
            .navigationTitle("编辑消息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("重新发送") {
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { onResend(trimmed) }
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
