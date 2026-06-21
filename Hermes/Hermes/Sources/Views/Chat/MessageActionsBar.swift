import SwiftUI

/// Per-message action row, mirroring Hermes's `components/MessageActionsBar.ets`.
/// - User message: copy / edit-resend / delete
/// - Assistant message: copy / regenerate / continue (only if resumable) / delete
struct MessageActionsBar: View {
    let message: Message
    var onCopy: () -> Void
    var onRegenerate: () -> Void
    var onContinue: () -> Void
    var onEditResend: () -> Void
    var onDelete: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            action("doc.on.doc", "复制", action: onCopy)
            if message.role == .assistant {
                action("arrow.clockwise", "重生", action: onRegenerate)
                if message.isResumable {
                    action("arrow.right.to.line", "继续", action: onContinue)
                }
            } else {
                action("pencil", "编辑", action: onEditResend)
            }
            action("trash", "删除", role: .destructive, action: onDelete)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            Capsule().fill(Color(.secondarySystemBackground))
        )
    }

    private func action(
        _ icon: String,
        _ label: String,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            Label(label, systemImage: icon)
                .labelStyle(.iconOnly)
                .font(.footnote)
                .frame(width: 30, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(role == .destructive ? Color.red.opacity(0.8) : Color.secondary)
    }
}
