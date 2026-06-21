import Foundation

/// GET /v1/models + a connectivity smoke-test.
struct ModelsAPI: Sendable {
    let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func listModels(baseURL: String, apiKey: String?, timeoutMs: Int = 15_000) async throws -> [String] {
        var normalized = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while normalized.hasSuffix("/") { normalized.removeLast() }
        // If the user pasted a full endpoint URL (e.g. .../v1/chat/completions),
        // strip the trailing path component so /models still works.
        if normalized.hasSuffix("/chat/completions") {
            normalized = String(normalized.dropLast("/chat/completions".count))
        }
        guard let url = URL(string: "\(normalized)/models") else {
            throw ApiError.invalidResponse
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let key = apiKey, !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        req.timeoutInterval = TimeInterval(max(timeoutMs, 1_000)) / 1_000

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            let detail = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw ApiError.httpStatus(code, detail?.isEmpty == false ? detail : nil)
        }
        struct Resp: Decodable { let data: [Item]?; struct Item: Decodable { let id: String } }
        let parsed = try JSONDecoder().decode(Resp.self, from: data)
        return (parsed.data ?? []).map(\.id).sorted()
    }

    /// Lightweight check: does GET /models return 200?
    func testConnection(baseURL: String, apiKey: String?, timeoutMs: Int = 15_000) async throws {
        _ = try await listModels(baseURL: baseURL, apiKey: apiKey, timeoutMs: timeoutMs)
    }
}
