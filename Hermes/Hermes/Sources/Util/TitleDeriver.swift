import Foundation

/// Derives a short conversation title from the first user message.
/// Strategy: trim, strip Markdown, take 8-16 CJK chars or 4-8 words, append "…".
enum TitleDeriver {
    static func derive(from text: String) -> String {
        let cleaned = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "新对话" }

        let stripped = stripMarkdown(cleaned)

        // CJK characters: take first 12
        if containsCJK(stripped) {
            let cjk = stripped.filter { isCJK($0) }
            let prefix = String(cjk.prefix(12))
            return cjk.count > 12 ? prefix + "…" : prefix
        }

        // Latin: take first 6 words
        let words = stripped.split(separator: " ", omittingEmptySubsequences: true).prefix(6)
        let joined = words.joined(separator: " ")
        return words.count == 6 ? joined + "…" : joined
    }

    private static func stripMarkdown(_ s: String) -> String {
        // Strip ** _ ` # > - at word boundaries.
        var out = s
        for ch in ["**", "~~", "##", "#", ">", "-"] {
            out = out.replacingOccurrences(of: ch, with: " ")
        }
        // Drop inline code ticks
        out = out.replacingOccurrences(of: "`", with: "")
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func containsCJK(_ s: String) -> Bool {
        s.contains { isCJK($0) }
    }

    private static func isCJK(_ scalar: Character) -> Bool {
        guard let ascii = scalar.asciiValue else { return true }
        return ascii < 0x80 ? false : true  // non-ASCII presence is a reasonable proxy
    }
}
