import Foundation

/// Pure SSE parser. Feeds in raw bytes (one URLSession chunk at a time),
/// yields a sequence of `SseEvent`s per `feed`/`flush` call.
///
/// Mirrors Hermes's `SseParsePure.ets:313-453` behavior:
/// - Buffers UTF-8 lines until a `\n\n` boundary
/// - Splits events on blank line
/// - Recognizes both `event:` and `data:` lines; multi-line `data:` is joined with `\n`
/// - `[DONE]` payload emits `.done`
/// - Any other JSON payload decoded as `StreamChunk`; `delta.content` (if String) emits `.chunk`
/// - `finish_reason ∈ {stop, length, content_filter, completed, end_turn}` emits `.done`
/// - `hermes.phase` event emits `.phase(...)` (consumer drops)
/// - `hermes.images` event emits `.image(...)` (consumer drops)
/// - BOM stripped if first byte
struct SseParser {
    private var pending: String = ""
    private static let terminalFinishReasons: Set<String> = [
        "stop", "length", "content_filter", "completed", "end_turn"
    ]

    mutating func feed(_ data: Data) -> [SseEvent] {
        guard !data.isEmpty else { return [] }
        var str = String(data: data, encoding: .utf8) ?? ""
        // Strip BOM if it appears at the very start of the stream.
        if str.hasPrefix("\u{FEFF}") { str.removeFirst() }
        // Normalize CRLF → LF.
        str = str.replacingOccurrences(of: "\r\n", with: "\n")
        pending += str

        var events: [SseEvent] = []
        while let boundary = pending.range(of: "\n\n") {
            let raw = String(pending[..<boundary.lowerBound])
            pending.removeSubrange(..<boundary.upperBound)
            events.append(contentsOf: parseEvent(raw))
        }
        return events
    }

    /// Drain whatever trailing bytes remain. Call once after the URLSession bytes loop ends.
    mutating func flush() -> [SseEvent] {
        guard !pending.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            pending = ""
            return []
        }
        let raw = pending
        pending = ""
        return parseEvent(raw)
    }

    // MARK: - Event parsing

    private func parseEvent(_ raw: String) -> [SseEvent] {
        var eventName = ""
        var dataLines: [String] = []

        for line in raw.split(separator: "\n", omittingEmptySubsequences: false) {
            let l = String(line)
            if l.isEmpty || l.hasPrefix(":") { continue }  // heartbeat / empty
            if let colon = l.firstIndex(of: ":") {
                let field = String(l[..<colon])
                var value = String(l[l.index(after: colon)...])
                if value.hasPrefix(" ") { value.removeFirst() }
                switch field {
                case "event": eventName = value
                case "data":
                    dataLines.append(value)
                default:
                    break
                }
            }
        }
        guard !dataLines.isEmpty else { return [] }
        let payload = dataLines.joined(separator: "\n")

        // Hermes extension events
        switch eventName {
        case "hermes.phase":
            return [.phase(payload)]
        case "hermes.images":
            if let item = decodeImage(payload) { return [.image(item)] }
            return []
        default:
            break
        }

        // Standard OpenAI chunks
        if payload == "[DONE]" { return [.done] }

        guard let chunk = decodeChunk(payload) else { return [] }
        var out: [SseEvent] = []
        if let content = chunk.choices.first?.delta.content {
            if case .text(let s) = content { out.append(.chunk(s)) }
            if case .raw(.array(let parts)) = content {
                out.append(contentsOf: parts.compactMap(decodeCitation).map(SseEvent.citation))
            }
        }
        if let reason = chunk.choices.first?.finishReason,
           Self.terminalFinishReasons.contains(reason) {
            out.append(.done)
        }
        return out
    }

    private func decodeCitation(_ value: JSONValue) -> Citation? {
        guard case .object(let object) = value,
              case .string("citation")? = object["type"],
              case .string(let url)? = object["url"] else { return nil }
        let index: Int
        if case .number(let number)? = object["index"] { index = Int(number) } else { return nil }
        let title: String = { if case .string(let value)? = object["title"] { value } else { "" } }()
        let snippet: String? = { if case .string(let value)? = object["snippet"] { value } else { nil } }()
        return Citation(index: index, title: title, url: url, snippet: snippet)
    }

    private func decodeChunk(_ payload: String) -> StreamChunk? {
        guard let data = payload.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(StreamChunk.self, from: data)
    }

    private func decodeImage(_ payload: String) -> HermesImageItem? {
        guard let data = payload.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(HermesImageItem.self, from: data)
    }
}
