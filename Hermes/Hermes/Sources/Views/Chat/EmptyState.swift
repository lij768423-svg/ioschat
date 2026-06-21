import SwiftUI

/// Empty-conversation greeting. Mirrors HarmonyOS `MessageList` empty state:
/// haloed avatar, time-based greeting, subtitle, tappable suggestion chips,
/// and a footer hint.
struct EmptyState: View {
    var onSuggestion: (String) -> Void = { _ in }

    private let suggestions: [(icon: String, text: String)] = [
        ("square.and.pencil", "帮我整理想法"),
        ("doc.plaintext", "分析一份内容"),
        ("ellipsis.message", "随便聊聊")
    ]

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(HermesTheme.system.palette.accentSoft)
                    .frame(width: 104, height: 104)
                    .opacity(0.42)
                HermesAvatar(size: 80, showHalo: false)
            }
            .padding(.bottom, 24)

            Text(greeting)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.bottom, 10)

            Text("Hermes 在这里，听你慢慢说。")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.bottom, 28)

            FlowChips(items: suggestions, onTap: onSuggestion)
                .padding(.horizontal, 12)

            Text("也可以发送图片或文件")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .padding(.top, 18)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case ..<6: return "夜深了，想聊点什么？"
        case ..<11: return "早上好，今天想聊点什么？"
        case ..<14: return "中午好，今天想聊点什么？"
        case ..<18: return "下午好，今天想聊点什么？"
        default: return "晚上好，今天想聊点什么？"
        }
    }
}

/// Center-wrapped suggestion chips.
private struct FlowChips: View {
    let items: [(icon: String, text: String)]
    let onTap: (String) -> Void

    var body: some View {
        WrapLayout(spacing: 8, lineSpacing: 8) {
            ForEach(items, id: \.text) { item in
                Button { onTap(item.text) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: item.icon)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(item.text)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 42)
                    .background(.thinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.primary.opacity(0.10), lineWidth: 0.7))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Minimal center-aligned wrapping layout for the chips row.
private struct WrapLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rows: [[CGSize]] = [[]]
        var lineWidth: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            let needed = (rows[rows.count - 1].isEmpty ? 0 : spacing) + size.width
            if lineWidth + needed > maxWidth, !rows[rows.count - 1].isEmpty {
                rows.append([size]); lineWidth = size.width
            } else {
                rows[rows.count - 1].append(size); lineWidth += needed
            }
        }
        let height = rows.map { $0.map(\.height).max() ?? 0 }.reduce(0, +)
            + CGFloat(max(0, rows.count - 1)) * lineSpacing
        return CGSize(width: maxWidth == .infinity ? lineWidth : maxWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var rows: [[(index: Int, size: CGSize)]] = [[]]
        var lineWidth: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            let needed = (rows[rows.count - 1].isEmpty ? 0 : spacing) + size.width
            if lineWidth + needed > maxWidth, !rows[rows.count - 1].isEmpty {
                rows.append([(i, size)]); lineWidth = size.width
            } else {
                rows[rows.count - 1].append((i, size)); lineWidth += needed
            }
        }
        var y = bounds.minY
        for row in rows {
            let rowWidth = row.map(\.size.width).reduce(0, +) + CGFloat(max(0, row.count - 1)) * spacing
            let rowHeight = row.map(\.size.height).max() ?? 0
            var x = bounds.minX + (maxWidth - rowWidth) / 2
            for item in row {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + (rowHeight - item.size.height) / 2),
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += rowHeight + lineSpacing
        }
    }
}
