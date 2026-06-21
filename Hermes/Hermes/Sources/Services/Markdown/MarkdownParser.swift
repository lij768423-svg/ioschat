import Foundation

/// Two-stage markdown parser:
///   1. Block pass: split source by blank lines, classify each block
///   2. Inline pass: turn each block's text into [InlineSpan]
///
/// Streaming support: if the source ends with an unclosed fenced code block,
/// the block is emitted as `codeBlock(..., partial: true)` so the UI can render
/// the partial without a layout jump.
enum MarkdownParser {
    static func parse(_ source: String) -> [Block] {
        var lines = source.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
        return parseBlocks(lines: &lines)
    }

    // MARK: - Block pass

    private static func parseBlocks(lines: inout [String]) -> [Block] {
        var blocks: [Block] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            // Blank line — skip and continue
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                i += 1
                continue
            }
            // Display math: $$ ... $$ or \[ ... \]. Delimiters may be on their
            // own lines or wrap a complete expression on one line.
            if let math = singleLineMath(line) {
                blocks.append(.mathBlock(math))
                i += 1
                continue
            }
            // Some OpenAI-compatible models ignore the delimiter instruction and
            // emit a complete equation on its own line (for example
            // `p(x) = ... exp(-\\frac12 x^T A x)`). Recognize only high-confidence,
            // CJK-free equation lines so prose containing prices or underscores is
            // never accidentally converted to math.
            if isLikelyBareMathLine(line) {
                blocks.append(.mathBlock(line.trimmingCharacters(in: .whitespaces)))
                i += 1
                continue
            }
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            if trimmedLine == "$$" || trimmedLine == "\\[" {
                let closing = trimmedLine == "$$" ? "$$" : "\\]"
                var mathLines: [String] = []
                i += 1
                while i < lines.count,
                      lines[i].trimmingCharacters(in: .whitespaces) != closing {
                    mathLines.append(lines[i])
                    i += 1
                }
                if i < lines.count { i += 1 }
                blocks.append(.mathBlock(mathLines.joined(separator: "\n")))
                continue
            }
            // HR
            if isHR(line) {
                blocks.append(.hr)
                i += 1
                continue
            }
            // Heading
            if let level = headingLevel(line) {
                let text = String(line.drop(while: { $0 == "#" }).drop(while: { $0 == " " }))
                blocks.append(.heading(level: level, inlines: parseInlines(text)))
                i += 1
                continue
            }
            // Fenced code block
            if line.hasPrefix("```") {
                let lang = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count, !lines[i].hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                let partial: Bool
                if i < lines.count, lines[i].hasPrefix("```") {
                    partial = false
                    i += 1  // consume closing fence
                } else {
                    // Source ended without closing fence → partial
                    partial = true
                }
                blocks.append(.codeBlock(
                    language: lang.isEmpty ? nil : lang,
                    code: codeLines.joined(separator: "\n"),
                    partial: partial
                ))
                continue
            }
            // Blockquote
            if line.hasPrefix("> ") || line == ">" {
                var quoteLines: [String] = []
                while i < lines.count, lines[i].hasPrefix(">") {
                    var l = lines[i]
                    if l.hasPrefix("> ") { l.removeFirst(2) }
                    else if l == ">" { l = "" }
                    quoteLines.append(l)
                    i += 1
                }
                // Keep each quoted source line as its own inner block. Feeding all
                // lines to parseBlocks at once would merge adjacent quote lines into
                // one paragraph, losing the blockquote's line boundaries.
                let innerBlocks = quoteLines.flatMap { quoteLine -> [Block] in
                    var innerLines = [quoteLine]
                    return parseBlocks(lines: &innerLines)
                }
                blocks.append(.blockquote(innerBlocks))
                continue
            }
            // List
            if isListItem(line) {
                let ordered = isOrderedListItem(line)
                var items: [[Block]] = []
                while i < lines.count, isListItem(lines[i]) {
                    var itemContent = lines[i]
                    // Strip the bullet/number
                    if ordered {
                        if let dot = itemContent.firstIndex(of: ".") {
                            itemContent = String(itemContent[itemContent.index(after: dot)...])
                                .drop(while: { $0 == " " }).description
                        }
                    } else {
                        // "- ", "* ", or "+ "
                        if itemContent.count >= 2 {
                            itemContent = String(itemContent.dropFirst(2))
                        } else {
                            itemContent = ""
                        }
                    }
                    var innerLines = [itemContent]
                    var nested = parseBlocks(lines: &innerLines)
                    items.append(nested)
                    i += 1
                }
                blocks.append(.list(ordered: ordered, items: items))
                continue
            }
            // Paragraph: collect until blank line / block boundary
            var paraLines: [String] = [line]
            i += 1
            while i < lines.count,
                  !lines[i].trimmingCharacters(in: .whitespaces).isEmpty,
                  !isHR(lines[i]),
                  headingLevel(lines[i]) == nil,
                  singleLineMath(lines[i]) == nil,
                  !isLikelyBareMathLine(lines[i]),
                  !["$$", "\\["].contains(lines[i].trimmingCharacters(in: .whitespaces)),
                  !lines[i].hasPrefix("```"),
                  !lines[i].hasPrefix(">"),
                  !isListItem(lines[i]) {
                paraLines.append(lines[i])
                i += 1
            }
            let text = paraLines.joined(separator: " ")
            blocks.append(.paragraph(parseInlines(text)))
        }
        return blocks
    }

    private static func isHR(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.count >= 3 else { return false }
        if t.allSatisfy({ $0 == "-" }) { return true }
        if t.allSatisfy({ $0 == "*" }) { return true }
        if t.allSatisfy({ $0 == "_" }) { return true }
        return false
    }

    private static func singleLineMath(_ line: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespaces)
        if t.count > 4, t.hasPrefix("$$"), t.hasSuffix("$$") {
            return String(t.dropFirst(2).dropLast(2))
        }
        if t.count > 4, t.hasPrefix("\\["), t.hasSuffix("\\]") {
            return String(t.dropFirst(2).dropLast(2))
        }
        return nil
    }

    private static func isLikelyBareMathLine(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, t.count <= 600, !containsCJK(t) else { return false }

        var score = 0
        if t.contains("=") || t.contains("≈") { score += 2 }
        if t.contains("∫") || t.contains("∑") || t.contains("∏") { score += 2 }
        if t.contains("√") || t.contains("∂") || t.contains("∞") { score += 1 }
        if t.contains("^{") || t.contains("_{") || t.contains("^-") { score += 1 }
        if t.contains("\\frac") || t.contains("\\sqrt") || t.contains("\\int") { score += 2 }
        if t.contains("exp(") || t.contains("erf(") || t.contains("Γ(") { score += 1 }
        if t.contains("π") || t.contains("Σ") || t.contains("μ") || t.contains("β") { score += 1 }
        return score >= 3
    }

    private static func containsCJK(_ value: String) -> Bool {
        value.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF:
                true
            default:
                false
            }
        }
    }

    private static func headingLevel(_ line: String) -> Int? {
        var level = 0
        for ch in line {
            if ch == "#" { level += 1; if level > 6 { return nil } }
            else { break }
        }
        guard level >= 1, level <= 6 else { return nil }
        let after = line.dropFirst(level)
        guard after.first == " " else { return nil }
        return level
    }

    private static func isListItem(_ line: String) -> Bool {
        if isOrderedListItem(line) { return true }
        if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") { return true }
        return false
    }

    private static func isOrderedListItem(_ line: String) -> Bool {
        // "1. ", "12. "
        var i = line.startIndex
        var sawDigit = false
        while i < line.endIndex, line[i].isNumber { sawDigit = true; i = line.index(after: i) }
        guard sawDigit, i < line.endIndex, line[i] == "." else { return false }
        let after = line.index(after: i)
        return after < line.endIndex && line[after] == " "
    }

    // MARK: - Inline pass

    static func parseInlines(_ text: String) -> [InlineSpan] {
        var spans: [InlineSpan] = []
        var buf = ""
        var i = text.startIndex

        func flush() {
            if !buf.isEmpty {
                spans.append(.text(buf))
                buf = ""
            }
        }

        while i < text.endIndex {
            let c = text[i]
            // Code `...`
            if c == "`" {
                if let close = text[text.index(after: i)...].firstIndex(of: "`") {
                    flush()
                    let code = String(text[text.index(after: i)..<close])
                    spans.append(.inlineCode(code))
                    i = text.index(after: close)
                    continue
                }
            }
            // Inline math: $...$ or \(...\). Currency-like "$100" without a
            // closing delimiter remains ordinary text.
            if c == "$", let match = parseInlineMath(text, startAt: i, opening: "$", closing: "$") {
                flush()
                spans.append(.math(match.source))
                i = match.nextIndex
                continue
            }
            if c == "\\", text[i...].hasPrefix("\\("),
               let match = parseInlineMath(text, startAt: i, opening: "\\(", closing: "\\)") {
                flush()
                spans.append(.math(match.source))
                i = match.nextIndex
                continue
            }
            // Image ![alt](url)
            if c == "!", text.index(after: i) < text.endIndex, text[text.index(after: i)] == "[" {
                if let linkSpan = tryParseLinkOrImage(text: text, startAt: i, isImage: true) {
                    flush()
                    spans.append(linkSpan.span)
                    i = linkSpan.nextIndex
                    continue
                }
            }
            // Link [text](url) or file [label](url ending in .pdf/.docx/.zip/...)
            if c == "[" {
                if let linkSpan = tryParseLinkOrImage(text: text, startAt: i, isImage: false) {
                    flush()
                    spans.append(linkSpan.span)
                    i = linkSpan.nextIndex
                    continue
                }
            }
            // Citation [N] (just a number)
            if c == "[" {
                if let cit = tryParseCitation(text: text, startAt: i) {
                    flush()
                    spans.append(cit.span)
                    i = cit.nextIndex
                    continue
                }
            }
            // Bold **...** or __...__
            if (c == "*" || c == "_"),
               let next = text.index(i, offsetBy: 1, limitedBy: text.endIndex),
               next < text.endIndex, text[next] == c,
               let (inner, after) = parseWrapping(text: text, startAt: i, marker: String(c) + String(c)) {
                flush()
                spans.append(.bold(parseInlines(inner)))
                i = after
                continue
            }
            // Italic *...* or _..._ — only when this is not either character of
            // a **/__ run. This matters when a malformed bold opener fails: after
            // rejecting its first character, the second must not become italic.
            if c == "*" || c == "_" {
                let previousIsSame = i > text.startIndex && text[text.index(before: i)] == c
                let next = text.index(after: i)
                let nextIsSame = next < text.endIndex && text[next] == c
                if !previousIsSame, !nextIsSame,
                   let (inner, after) = parseWrapping(text: text, startAt: i, marker: String(c)) {
                    flush()
                    spans.append(.italic(parseInlines(inner)))
                    i = after
                    continue
                }
            }
            // Strike ~~...~~
            if c == "~",
               let next = text.index(i, offsetBy: 1, limitedBy: text.endIndex),
               next < text.endIndex, text[next] == "~",
               let (inner, after) = parseWrapping(text: text, startAt: i, marker: "~~") {
                flush()
                spans.append(.strike(parseInlines(inner)))
                i = after
                continue
            }
            buf.append(c)
            i = text.index(after: i)
        }
        flush()
        return spans
    }

    // MARK: - Inline helpers

    private static let fileExtensions: Set<String> = [
        "pdf", "docx", "doc", "xls", "xlsx", "ppt", "pptx", "zip", "rar", "7z", "tar", "gz"
    ]

    private struct MathMatch { let source: String; let nextIndex: String.Index }

    private static func parseInlineMath(
        _ text: String,
        startAt: String.Index,
        opening: String,
        closing: String
    ) -> MathMatch? {
        guard let innerStart = text.index(startAt, offsetBy: opening.count, limitedBy: text.endIndex),
              innerStart < text.endIndex else { return nil }
        var cursor = innerStart
        while cursor < text.endIndex {
            if text[cursor...].hasPrefix(closing), cursor > innerStart {
                let source = String(text[innerStart..<cursor])
                guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return MathMatch(
                    source: source,
                    nextIndex: text.index(cursor, offsetBy: closing.count)
                )
            }
            cursor = text.index(after: cursor)
        }
        return nil
    }

    private struct LinkMatch { let span: InlineSpan; let nextIndex: String.Index }

    private static func tryParseLinkOrImage(
        text: String, startAt: String.Index, isImage: Bool
    ) -> LinkMatch? {
        var cursor = startAt
        if isImage {
            // caller already verified '!' but we'll be defensive
            cursor = text.index(after: cursor)
        }
        guard cursor < text.endIndex, text[cursor] == "[" else { return nil }
        guard let labelEnd = text[cursor...].firstIndex(of: "]") else { return nil }
        let label = String(text[text.index(after: cursor)..<labelEnd])
        var afterLabel = text.index(after: labelEnd)
        guard afterLabel < text.endIndex, text[afterLabel] == "(" else { return nil }
        guard let urlEnd = text[afterLabel...].firstIndex(of: ")") else { return nil }
        let url = String(text[text.index(after: afterLabel)..<urlEnd])
        let span: InlineSpan
        if isImage {
            span = .image(alt: label, url: url)
        } else if isFileURL(url) {
            span = .file(label: label.isEmpty ? url : label, url: url)
        } else {
            span = .link(text: label, url: url)
        }
        return LinkMatch(span: span, nextIndex: text.index(after: urlEnd))
    }

    private static func isFileURL(_ url: String) -> Bool {
        let lower = url.lowercased()
        // Skip http(s) URLs unless they end in a file extension
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return fileExtensions.contains { lower.hasSuffix(".\($0)") }
        }
        return fileExtensions.contains { lower.hasSuffix(".\($0)") }
    }

    private struct CitationMatch { let span: InlineSpan; let nextIndex: String.Index }

    private static func tryParseCitation(
        text: String, startAt: String.Index
    ) -> CitationMatch? {
        var cursor = text.index(after: startAt)
        var digits = ""
        while cursor < text.endIndex, text[cursor].isNumber {
            digits.append(text[cursor])
            cursor = text.index(after: cursor)
        }
        guard !digits.isEmpty, cursor < text.endIndex, text[cursor] == "]" else { return nil }
        guard let n = Int(digits) else { return nil }
        return CitationMatch(
            span: .citation(index: n),
            nextIndex: text.index(after: cursor)
        )
    }

    /// Try to match `<marker>...<marker>`. Returns inner text and index just after the
    /// closing marker. Returns nil if the closing marker is missing (we don't want
    /// to consume a stray `*`).
    private static func parseWrapping(
        text: String, startAt: String.Index, marker: String
    ) -> (String, String.Index)? {
        // startAt is the position of the opening marker. Inner starts AFTER the
        // opening marker, not after startAt itself.
        guard let start = text.index(
            startAt, offsetBy: marker.count, limitedBy: text.endIndex
        ) else { return nil }
        var i = start
        while i < text.endIndex {
            if text[i...].hasPrefix(marker) {
                // A one-character delimiter must not consume either half of a
                // double-character delimiter (for example, italic stealing `**`).
                let belongsToLongerRun: Bool
                if marker.count == 1 {
                    let sameCharacterBefore = i > start && text[text.index(before: i)] == text[i]
                    let afterMarker = text.index(after: i)
                    let sameCharacterAfter = afterMarker < text.endIndex && text[afterMarker] == text[i]
                    belongsToLongerRun = sameCharacterBefore || sameCharacterAfter
                } else {
                    belongsToLongerRun = false
                }

                if !belongsToLongerRun && i > start {
                    let inner = String(text[start..<i])
                    return (inner, text.index(i, offsetBy: marker.count))
                }
            }
            i = text.index(after: i)
        }
        return nil
    }
}
