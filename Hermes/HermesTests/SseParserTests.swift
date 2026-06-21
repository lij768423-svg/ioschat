import XCTest
@testable import Hermes

final class SseParserTests: XCTestCase {
    func test_structuredCitationPartEmitsCitation() {
        var parser = SseParser()
        let raw = #"data: {"choices":[{"delta":{"content":[{"type":"citation","index":1,"title":"示例","url":"https://example.com","snippet":"摘要"}]},"finish_reason":null}]}"# + "\n\n"
        let events = parser.feed(Data(raw.utf8))
        guard case .citation(let citation) = events.first else { return XCTFail("expected citation") }
        XCTAssertEqual(citation.index, 1)
        XCTAssertEqual(citation.title, "示例")
        XCTAssertEqual(citation.url, "https://example.com")
        XCTAssertEqual(citation.snippet, "摘要")
    }

    // MARK: helpers

    private func feed(_ parser: inout SseParser, _ s: String) -> [SseEvent] {
        parser.feed(Data(s.utf8))
    }

    // MARK: tests

    func test_parsesSingleCompleteChunk() {
        var p = SseParser()
        let json = #"data: {"choices":[{"delta":{"content":"Hello"},"finish_reason":null}]}"# + "\n\n"
        let evs = feed(&p, json)
        XCTAssertEqual(evs.count, 1)
        guard case .chunk(let s) = evs[0] else { return XCTFail("expected chunk") }
        XCTAssertEqual(s, "Hello")
    }

    func test_parsesChunkAcrossByteBoundary() {
        var p = SseParser()
        let first = #"data: {"choices":[{"delta":{"content":"He"#  // no \n\n yet
        let second = #"llo"}}]}"# + "\n\n"
        let e1 = feed(&p, first)
        XCTAssertTrue(e1.isEmpty, "incomplete event must not yield yet")
        let e2 = feed(&p, second)
        XCTAssertEqual(e2.count, 1)
        guard case .chunk(let s) = e2[0] else { return XCTFail("expected chunk") }
        XCTAssertEqual(s, "Hello")
    }

    func test_normalizesCRLF() {
        var p = SseParser()
        let s = "data: {\"choices\":[{\"delta\":{\"content\":\"X\"}}]}\r\n\r\n"
        let evs = feed(&p, s)
        XCTAssertEqual(evs.count, 1)
        guard case .chunk(let c) = evs[0] else { return XCTFail() }
        XCTAssertEqual(c, "X")
    }

    func test_stripsBOMAtStart() {
        var p = SseParser()
        let bom = "\u{FEFF}"
        let s = bom + "data: {\"choices\":[{\"delta\":{\"content\":\"y\"}}]}\n\n"
        let evs = feed(&p, s)
        XCTAssertEqual(evs.count, 1)
    }

    func test_doneMarkerEmitsDone() {
        var p = SseParser()
        let evs = feed(&p, "data: [DONE]\n\n")
        XCTAssertEqual(evs.count, 1)
        guard case .done = evs[0] else { return XCTFail("expected .done") }
    }

    func test_finishReasonStopEmitsDone() {
        var p = SseParser()
        let s = #"data: {"choices":[{"delta":{},"finish_reason":"stop"}]}"# + "\n\n"
        let evs = feed(&p, s)
        XCTAssertTrue(evs.contains(where: { if case .done = $0 { return true }; return false }))
    }

    func test_finishReasonLengthEmitsDone() {
        var p = SseParser()
        let s = #"data: {"choices":[{"delta":{},"finish_reason":"length"}]}"# + "\n\n"
        let evs = feed(&p, s)
        XCTAssertTrue(evs.contains(where: { if case .done = $0 { return true }; return false }))
    }

    func test_hermesPhaseIsEmittedAsPhase() {
        var p = SseParser()
        let s = "event: hermes.phase\ndata: {\"phase\":\"thinking\"}\n\n"
        let evs = feed(&p, s)
        XCTAssertEqual(evs.count, 1)
        guard case .phase(let payload) = evs[0] else { return XCTFail("expected .phase") }
        XCTAssertTrue(payload.contains("thinking"))
    }

    func test_hermesImagesIsEmittedAsImage() {
        var p = SseParser()
        let s = "event: hermes.images\n" +
            #"data: {"url":"https://x/a.png","alt":"a","width":100,"height":50}"# + "\n\n"
        let evs = feed(&p, s)
        XCTAssertEqual(evs.count, 1)
        guard case .image(let item) = evs[0] else { return XCTFail("expected .image") }
        XCTAssertEqual(item.url, "https://x/a.png")
    }

    func test_unknownEventNameWithDataStillEmitsChunk() {
        // OpenAI sometimes sends `event: message` with the data line.
        // Our parser falls back to OpenAI parsing when eventName is not hermes.*.
        var p = SseParser()
        let s = "event: message\n" +
            "data: {\"choices\":[{\"delta\":{\"content\":\"hi\"}}]}\n\n"
        let evs = feed(&p, s)
        XCTAssertEqual(evs.count, 1)
        guard case .chunk(let c) = evs[0] else { return XCTFail() }
        XCTAssertEqual(c, "hi")
    }

    func test_malformedJSONDoesNotCrash() {
        var p = SseParser()
        let evs = feed(&p, "data: {not json\n\n")
        XCTAssertEqual(evs.count, 0, "malformed JSON is dropped, not crashed")
    }

    func test_heartbeatCommentLinesIgnored() {
        var p = SseParser()
        let s = ": ping\n\n"  // comment-only SSE event
        let evs = feed(&p, s)
        XCTAssertEqual(evs.count, 0)
    }

    func test_flushDrainsTrailingEventWithoutNewline() {
        var p = SseParser()
        let s = #"data: {"choices":[{"delta":{"content":"tail"}}]}"#
        _ = feed(&p, s)
        let evs = p.flush()
        XCTAssertEqual(evs.count, 1)
        guard case .chunk(let c) = evs[0] else { return XCTFail() }
        XCTAssertEqual(c, "tail")
    }

    func test_multipleEventsInOneChunk() {
        var p = SseParser()
        let s = #"data: {"choices":[{"delta":{"content":"a"}}]}"# + "\n\n" +
                #"data: {"choices":[{"delta":{"content":"b"}}]}"# + "\n\n" +
                "data: [DONE]\n\n"
        let evs = feed(&p, s)
        let chunks = evs.compactMap { ev -> String? in
            if case .chunk(let s) = ev { return s } else { return nil }
        }
        XCTAssertEqual(chunks, ["a", "b"])
        XCTAssertTrue(evs.contains(where: { if case .done = $0 { return true }; return false }))
    }
}
