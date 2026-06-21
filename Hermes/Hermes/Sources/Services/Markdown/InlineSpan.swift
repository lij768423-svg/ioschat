import Foundation

// MARK: - Inline span AST

enum InlineSpan: Equatable, Sendable, Hashable {
    case text(String)
    case bold([InlineSpan])
    case italic([InlineSpan])
    case strike([InlineSpan])
    case inlineCode(String)
    case math(String)
    case link(text: String, url: String)
    case image(alt: String, url: String)
    case file(label: String, url: String)
    case citation(index: Int)
}

extension InlineSpan: Identifiable {
    /// Stable id so SwiftUI ForEach can keep unchanged spans alive during streaming.
    /// Counts are not sufficient on their own (e.g. text("a") vs text("b") with same
    /// length), so we incorporate a content digest for text-like spans.
    var id: String {
        switch self {
        case .text(let s):        "t-\(s.count)-\(s.hashValue)"
        case .bold(let xs):       "b-\(xs.count)-\(xs.first?.id ?? "0")"
        case .italic(let xs):     "i-\(xs.count)-\(xs.first?.id ?? "0")"
        case .strike(let xs):     "s-\(xs.count)-\(xs.first?.id ?? "0")"
        case .inlineCode(let s):  "c-\(s.count)-\(s.hashValue)"
        case .math(let s):        "m-\(s.count)-\(s.hashValue)"
        case .link(let t, let u): "l-\(t.count)-\(u.hashValue)"
        case .image(let a, let u):"im-\(a.count)-\(u.hashValue)"
        case .file(let l, let u): "f-\(l.count)-\(u.hashValue)"
        case .citation(let n):    "[\(n)]"
        }
    }
}
