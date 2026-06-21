import SwiftUI

/// Renders [InlineSpan] as AttributedString. Markdown spans are styled; text is plain.
struct InlineSpanView: View {
    let spans: [InlineSpan]

    var body: some View {
        Text(InlineSpanBuilder.build(spans: spans))
            .textSelection(.enabled)
    }
}

/// Internal helper so MarkdownView (and tests) can reuse the same span → AttributedString
/// conversion without going through the View itself.
enum InlineSpanBuilder {
    static func build(spans: [InlineSpan]) -> AttributedString {
        var out = AttributedString()
        for span in spans { out.append(build(span)) }
        return out
    }

    static func build(_ span: InlineSpan) -> AttributedString {
        switch span {
        case .text(let s):
            return AttributedString(s)
        case .bold(let inner):
            var a = AttributedString()
            for s in inner { a.append(build(s)) }
            a.font = .body.weight(.bold)
            return a
        case .italic(let inner):
            var a = AttributedString()
            for s in inner { a.append(build(s)) }
            a.font = .body.italic()
            return a
        case .strike(let inner):
            var a = AttributedString()
            for s in inner { a.append(build(s)) }
            a.strikethroughStyle = .single
            return a
        case .inlineCode(let s):
            var a = AttributedString(s)
            a.font = .system(.body, design: .monospaced)
            a.backgroundColor = .secondary.opacity(0.15)
            return a
        case .math(let s):
            // Math-containing paragraphs are normally rendered by MathParagraphView.
            // Keep a readable fallback for accessibility/failed web rendering.
            var a = AttributedString(s)
            a.font = .system(.body, design: .serif)
            return a
        case .link(let label, let url):
            var a = AttributedString(label)
            if let u = URL(string: url) {
                a.link = u
            }
            a.foregroundColor = .accentColor
            a.underlineStyle = .single
            return a
        case .image(let alt, _):
            var a = AttributedString("[\(alt)]")
            a.font = .body.italic()
            a.foregroundColor = .secondary
            return a
        case .file(let label, let url):
            var a = AttributedString("📎 \(label)")
            a.foregroundColor = .accentColor
            if let u = URL(string: url) {
                a.link = u
            }
            return a
        case .citation(let n):
            var a = AttributedString("[\(n)]")
            a.foregroundColor = .accentColor
            a.font = .caption.weight(.semibold)
            a.baselineOffset = 4
            return a
        }
    }
}
