import Foundation

/// High-level SSE chat client. Combines RequestBuilder + SseStreamer.
struct ApiClient: Sendable {
    let streamer: SseStreamer
    let session: URLSession

    init(streamer: SseStreamer = .init(), session: URLSession = .shared) {
        self.streamer = streamer
        self.session = session
    }

    /// Open a streaming chat. Caller consumes the returned stream until `.done` or `.error`.
    func streamChat(
        config: AppConfig,
        apiKey: String?,
        history: [Message]
    ) throws -> AsyncThrowingStream<SseEvent, Error> {
        let urlString = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !urlString.isEmpty else { throw ApiError.missingBaseURL }

        let normalized = normalizeBaseURL(urlString)
        // If the user pasted the full /chat/completions URL, use it as-is.
        // Otherwise, append the path. This makes both forms work:
        //   http://localhost:11434/v1
        //   http://localhost:11434/v1/chat/completions
        let fullURL: String
        if normalized.hasSuffix("/chat/completions") {
            fullURL = normalized
        } else {
            fullURL = "\(normalized)/chat/completions"
        }
        guard let url = URL(string: fullURL) else {
            throw ApiError.invalidResponse
        }
        let body = try RequestBuilder.makeBody(config: config, history: history, stream: config.enableStream)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = body
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.enableStream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        if let key = apiKey, !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        // URLRequest.timeoutInterval is an inactivity timeout for the whole transfer,
        // not merely TCP connect time. A 15s value prematurely killed image uploads
        // and vision inference. Keep the request alive through the configured stream
        // idle window; SseStreamer applies the finer stage-specific limits.
        req.timeoutInterval = TimeInterval(max(config.streamIdleTimeoutMs, 60_000)) / 1_000
        if !config.enableStream {
            return nonStreamingChat(request: req)
        }
        let configuredStreamer = SseStreamer(
            session: session,
            firstDataTimeoutSeconds: TimeInterval(max(config.firstDataTimeoutMs, 1_000)) / 1_000,
            idleTimeoutSeconds: TimeInterval(max(config.streamIdleTimeoutMs, 1_000)) / 1_000
        )
        return configuredStreamer.stream(request: req)
    }

    private func nonStreamingChat(request: URLRequest) -> AsyncThrowingStream<SseEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse else { throw ApiError.invalidResponse }
                    guard (200..<300).contains(http.statusCode) else {
                        let detail = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                        throw ApiError.httpStatus(http.statusCode, detail?.isEmpty == false ? detail : nil)
                    }
                    let decoded = try JSONDecoder().decode(NonStreamResponse.self, from: data)
                    guard let content = decoded.choices.first?.message.content else {
                        throw ApiError.decoding("响应中没有回复内容")
                    }
                    continuation.yield(.chunk(content))
                    continuation.yield(.done)
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Trim trailing slash; preserves any path the user already provided.
    private func normalizeBaseURL(_ s: String) -> String {
        var trimmed = s
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        return trimmed
    }
}

private struct NonStreamResponse: Decodable {
    let choices: [Choice]
    struct Choice: Decodable { let message: MessageBody }
    struct MessageBody: Decodable { let content: String }
}
