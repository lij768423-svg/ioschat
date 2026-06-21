import Foundation

/// One terminal or chunk-emitting unit produced by the SSE parser.
/// MVP drops `hermes.phase` / `hermes.images` silently — the parser does not crash on them.
enum SseEvent: Sendable {
    case chunk(String)            // delta text from `choices[0].delta.content`
    case done                     // [DONE] or terminal `finish_reason`
    case phase(String)            // hermes.phase — ignored by MVP consumers
    case image(HermesImageItem)   // hermes.images — ignored by MVP consumers
    case citation(Citation)
}

/// Hermes extension's image payload. Parsed but not displayed in MVP.
struct HermesImageItem: Codable, Sendable {
    let url: String
    let alt: String?
    let width: Int?
    let height: Int?
}
