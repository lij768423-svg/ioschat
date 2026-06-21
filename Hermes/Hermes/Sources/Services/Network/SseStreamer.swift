import Foundation

/// Wraps URLSession.bytes(for:) in an `AsyncThrowingStream<SseEvent, Error>`,
/// driving `SseParser` chunk-by-chunk. Cancellation propagates via `Task.cancel()`.
struct SseStreamer: Sendable {
    let session: URLSession
    let firstDataTimeoutSeconds: TimeInterval
    let idleTimeoutSeconds: TimeInterval

    init(
        session: URLSession = .shared,
        firstDataTimeoutSeconds: TimeInterval = 45,
        idleTimeoutSeconds: TimeInterval = 180
    ) {
        self.session = session
        self.firstDataTimeoutSeconds = firstDataTimeoutSeconds
        self.idleTimeoutSeconds = idleTimeoutSeconds
    }

    /// Open the SSE request. The returned stream yields events; the URLSession
    /// task is cancelled if the consuming Task is cancelled.
    func stream(request: URLRequest) -> AsyncThrowingStream<SseEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        throw ApiError.invalidResponse
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        var errorData = Data()
                        for try await byte in bytes {
                            if errorData.count >= 16 * 1024 { break }
                            errorData.append(byte)
                        }
                        let detail = String(data: errorData, encoding: .utf8)?
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        throw ApiError.httpStatus(http.statusCode, detail?.isEmpty == false ? detail : nil)
                    }

                    var parser = SseParser()
                    var firstChunkDeadline: Date?
                    var idleDeadline: Date?
                    var sawFirstChunk = false
                    var buffer = Data()
                    buffer.reserveCapacity(8 * 1024)

                    for try await byte in bytes {
                        if Task.isCancelled {
                            continuation.finish(throwing: CancellationError())
                            return
                        }
                        buffer.append(byte)
                        // Flush when we have a full event boundary or buffer grows large.
                        if buffer.count >= 8 * 1024 || buffer.containsDoubleNewline {
                            let chunk = buffer
                            buffer.removeAll(keepingCapacity: true)
                            try processChunk(
                                buffer: chunk,
                                parser: &parser,
                                sawFirstChunk: &sawFirstChunk,
                                firstChunkDeadline: &firstChunkDeadline,
                                idleDeadline: &idleDeadline,
                                continuation: continuation
                            )
                        }
                    }
                    if !buffer.isEmpty {
                        try processChunk(
                            buffer: buffer,
                            parser: &parser,
                            sawFirstChunk: &sawFirstChunk,
                            firstChunkDeadline: &firstChunkDeadline,
                            idleDeadline: &idleDeadline,
                            continuation: continuation
                        )
                    }
                    for ev in parser.flush() { continuation.yield(ev) }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: CancellationError())
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Drain a buffered Data blob: enforce timers, run the parser, yield events.
    private func processChunk(
        buffer: Data,
        parser: inout SseParser,
        sawFirstChunk: inout Bool,
        firstChunkDeadline: inout Date?,
        idleDeadline: inout Date?,
        continuation: AsyncThrowingStream<SseEvent, Error>.Continuation
    ) throws {
        let now = Date()
        if !sawFirstChunk {
            if firstChunkDeadline == nil { firstChunkDeadline = now }
            if let d = firstChunkDeadline, now.timeIntervalSince(d) > firstDataTimeoutSeconds {
                throw ApiError.firstByteTimeout
            }
        } else if let d = idleDeadline, now.timeIntervalSince(d) > idleTimeoutSeconds {
            throw ApiError.idleTimeout
        }
        let events = parser.feed(buffer)
        for ev in events {
            if case .chunk = ev {
                sawFirstChunk = true
                idleDeadline = now
            }
            continuation.yield(ev)
            if case .done = ev {
                continuation.finish()
                return
            }
        }
        idleDeadline = now
    }
}

enum ApiError: Error, LocalizedError, Sendable {
    case invalidResponse
    case httpStatus(Int, String? = nil)
    case firstByteTimeout
    case idleTimeout
    case decoding(String)
    case missingApiKey
    case missingBaseURL

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "服务器响应无效"
        case .httpStatus(let status, let detail):
            if let detail { "HTTP \(status)：\(detail)" } else { "HTTP \(status)" }
        case .firstByteTimeout: "等待首字节超时"
        case .idleTimeout: "流式空闲超时"
        case .decoding(let s): "解析失败:\(s)"
        case .missingApiKey: "未设置 API Key"
        case .missingBaseURL: "未设置 Base URL"
        }
    }
}

private extension Data {
    /// True if the buffer contains two consecutive newline bytes (LF LF),
    /// or one CR LF CR LF pair. Cheap O(n) scan; called at most once per
    /// 8 KB chunk.
    var containsDoubleNewline: Bool {
        guard count >= 2 else { return false }
        return withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Bool in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return false }
            let n = raw.count
            var i = 0
            while i < n - 1 {
                if base[i] == 0x0A && base[i + 1] == 0x0A { return true }  // \n\n
                if base[i] == 0x0D && base[i + 1] == 0x0A &&
                   i + 3 < n && base[i + 2] == 0x0D && base[i + 3] == 0x0A { return true }  // \r\n\r\n
                i += 1
            }
            return false
        }
    }
}
