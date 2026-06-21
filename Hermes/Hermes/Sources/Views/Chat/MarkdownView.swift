import SwiftUI
import WebKit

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
            if inlines.contains(where: { if case .math = $0 { true } else { false } }) {
                return AnyView(MathParagraphView(spans: inlines))
            }
            return AnyView(InlineSpanView(spans: inlines).fixedSize(horizontal: false, vertical: true))
        case .mathBlock(let source):
            return AnyView(MathFormulaView(source: source, displayMode: true))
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

// MARK: - Math rendering

/// Renders only formula-bearing Markdown fragments in MathJax. Normal Markdown stays
/// native SwiftUI, preserving scrolling, selection and the existing block renderer.
private struct MathParagraphView: View {
    let spans: [InlineSpan]

    var body: some View {
        MathWebView(htmlBody: MathHTMLBuilder.html(for: spans), displayMode: false)
            .accessibilityLabel(MathHTMLBuilder.plainText(for: spans))
    }
}

private struct MathFormulaView: View {
    let source: String
    let displayMode: Bool

    var body: some View {
        MathWebView(htmlBody: "\\[\(MathHTMLBuilder.escape(source))\\]", displayMode: displayMode)
            .accessibilityLabel("数学公式：\(source)")
    }
}

private struct MathWebView: UIViewRepresentable {
    let htmlBody: String
    let displayMode: Bool
    @State private var height: CGFloat = 28

    func makeCoordinator() -> Coordinator { Coordinator(height: $height) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(context.coordinator, name: "size")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInset = .zero
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let signature = htmlBody.hashValue
        guard context.coordinator.signature != signature else { return }
        context.coordinator.signature = signature
        webView.loadHTMLString(document, baseURL: URL(string: "https://cdn.jsdelivr.net"))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: WKWebView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 280, height: height)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "size")
    }

    private var document: String {
        """
        <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
        <script>window.MathJax={tex:{inlineMath:[['$','$'],['\\\\(','\\\\)']],displayMath:[['$$','$$'],['\\\\[','\\\\]']]},svg:{fontCache:'local'}};</script>
        <script defer src="https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-svg.js"></script>
        <style>
        :root{color-scheme:light dark} html,body{margin:0;padding:0;background:transparent;overflow:hidden}
        body{font:-apple-system-body;color:CanvasText;line-height:1.48;word-break:break-word}
        a{color:#d6852e} code{font-family:ui-monospace,SFMono-Regular,monospace;background:rgba(127,127,127,.16);padding:1px 4px;border-radius:4px}
        mjx-container{margin:\(displayMode ? "5px 0" : "0")!important;max-width:100%;overflow-x:auto;overflow-y:hidden}
        </style></head><body><div id="content">\(htmlBody)</div>
        <script>
        function report(){window.webkit.messageHandlers.size?.postMessage(Math.ceil(document.documentElement.scrollHeight));}
        window.addEventListener('load',()=>{MathJax.startup.promise.then(()=>{report();setTimeout(report,80);});});
        </script></body></html>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        @Binding var height: CGFloat
        var signature: Int?

        init(height: Binding<CGFloat>) {
            _height = height
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "size", let value = message.body as? NSNumber else { return }
            height = max(24, CGFloat(truncating: value))
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript("document.documentElement.scrollHeight") { value, _ in
                if let number = value as? NSNumber {
                    self.height = max(24, CGFloat(truncating: number))
                }
            }
        }
    }
}

private enum MathHTMLBuilder {
    static func html(for spans: [InlineSpan]) -> String {
        spans.map(html).joined()
    }

    static func html(_ span: InlineSpan) -> String {
        switch span {
        case .text(let value): escape(value)
        case .bold(let children): "<strong>\(children.map(html).joined())</strong>"
        case .italic(let children): "<em>\(children.map(html).joined())</em>"
        case .strike(let children): "<s>\(children.map(html).joined())</s>"
        case .inlineCode(let value): "<code>\(escape(value))</code>"
        case .math(let value): "\\(\(escape(value))\\)"
        case .link(let text, let url): "<a href=\"\(escape(url))\">\(escape(text))</a>"
        case .image(let alt, _): escape("[\(alt)]")
        case .file(let label, _): escape("附件：\(label)")
        case .citation(let index): "<sup>[\(index)]</sup>"
        }
    }

    static func plainText(for spans: [InlineSpan]) -> String {
        spans.map { span in
            switch span {
            case .text(let value), .inlineCode(let value), .math(let value): value
            case .bold(let children), .italic(let children), .strike(let children): plainText(for: children)
            case .link(let text, _): text
            case .image(let alt, _): alt
            case .file(let label, _): label
            case .citation(let index): "[\(index)]"
            }
        }.joined()
    }

    static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
