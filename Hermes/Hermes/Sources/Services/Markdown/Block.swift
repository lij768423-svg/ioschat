import Foundation

// MARK: - Block AST

enum Block: Equatable, Sendable, Hashable {
    case heading(level: Int, inlines: [InlineSpan])
    case paragraph([InlineSpan])
    case mathBlock(String)
    case codeBlock(language: String?, code: String, partial: Bool)
    case blockquote([Block])
    case list(ordered: Bool, items: [[Block]])
    case hr
}

extension Block: Identifiable {
    /// Stable id derived from structural fields. Used by SwiftUI ForEach so that
    /// unchanged blocks during streaming are NOT recreated.
    var id: String {
        switch self {
        case .heading(let level, let inlines):
            "h\(level)-\(inlines.fingerprint)"
        case .paragraph(let inlines):
            "p-\(inlines.fingerprint)"
        case .mathBlock(let source):
            "m-\(source.count)-\(source.hashValue)"
        case .codeBlock(let lang, let code, let partial):
            "c-\(lang ?? "")-\(code.count)-\(partial ? 1 : 0)"
        case .blockquote(let children):
            "q-\(children.count)-\(children.first?.id ?? "0")"
        case .list(let ordered, let items):
            "l\(ordered ? 1 : 0)-\(items.count)"
        case .hr:
            "hr"
        }
    }
}

private extension Array where Element == InlineSpan {
    var fingerprint: String {
        var h = Hasher()
        for span in self { h.combine(span.id) }
        let v = h.finalize()
        return "\(count)-\(v)"
    }
}
