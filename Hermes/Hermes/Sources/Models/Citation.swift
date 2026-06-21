import Foundation

struct Citation: Codable, Hashable, Sendable {
    let index: Int
    let title: String
    let url: String
    let snippet: String?

    init(index: Int, title: String, url: String, snippet: String? = nil) {
        self.index = index
        self.title = title
        self.url = url
        self.snippet = snippet
    }
}
