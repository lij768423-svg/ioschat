import SwiftUI

/// Renders a [Block] AST as SwiftUI. Keyed by `block.id` so unchanged blocks
/// during streaming are NOT recreated.
struct MarkdownView: View {
    let source: String

    var body: some View {
        let blocks = MarkdownParser.parse(source)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks, id: \.id) { block in
                render(block)
            }
        }
    }

    private func render(_ block: Block) -> AnyView {
        switch block {
        case .heading(let level, let inlines):
            return AnyView(
                Text(attributedFor(inlines))
                    .font(headingFont(level: level))
                    .padding(.top, 4)
            )
        case .paragraph(let inlines):
            if inlines.contains(where: { if case .image = $0 { true } else { false } }) {
                return AnyView(
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(inlines.enumerated()), id: \.offset) { _, span in
                            if case .image(let alt, let url) = span {
                                MessageImageView(source: url, alt: alt)
                            } else {
                                InlineSpanView(spans: [span]).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                )
            }
            return AnyView(InlineSpanView(spans: inlines).fixedSize(horizontal: false, vertical: true))
        case .codeBlock(let lang, let code, let partial):
            return AnyView(CodeBlockView(language: lang, code: code, partial: partial))
        case .blockquote(let inner):
            return AnyView(
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(inner.indices, id: \.self) { i in
                        render(inner[i])
                    }
                }
                .padding(.leading, 12)
                .overlay(
                    Rectangle()
                        .fill(Color.secondary.opacity(0.3))
                        .frame(width: 3)
                        .padding(.vertical, 2),
                    alignment: .leading
                )
            )
        case .list(let ordered, let items):
            return AnyView(
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(items.indices, id: \.self) { idx in
                        HStack(alignment: .top, spacing: 6) {
                            Text(ordered ? "\(idx + 1)." : "•")
                                .font(.body.monospacedDigit())
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(items[idx].indices, id: \.self) { j in
                                    render(items[idx][j])
                                }
                            }
                        }
                    }
                }
            )
        case .hr:
            return AnyView(Divider().padding(.vertical, 4))
        }
    }
    private func attributedFor(_ spans: [InlineSpan]) -> AttributedString {
        var out = AttributedString()
        for s in spans {
            out.append(InlineSpanBuilder.build(s))
        }
        return out
    }

    private func headingFont(level: Int) -> Font {
        switch level {
        case 1: .title.weight(.bold)
        case 2: .title2.weight(.bold)
        case 3: .title3.weight(.semibold)
        default: .headline
        }
    }
}
