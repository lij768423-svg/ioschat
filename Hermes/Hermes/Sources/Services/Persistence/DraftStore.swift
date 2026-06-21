import Foundation

struct ConversationDraft: Codable, Sendable, Equatable {
    var text: String = ""
    var attachments: [Attachment] = []
    var isEmpty: Bool { text.isEmpty && attachments.isEmpty }
}

actor DraftStore {
    static let shared = DraftStore()
    private let fileURL: URL
    private var drafts: [String: ConversationDraft] = [:]
    private var loaded = false
    private var saveTask: Task<Void, Never>?

    init(fileURL: URL? = nil) {
        if let fileURL { self.fileURL = fileURL; return }
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Hermes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("drafts.json")
    }

    func draft(for conversationID: String) -> ConversationDraft {
        loadIfNeeded()
        return drafts[conversationID] ?? .init()
    }

    func update(_ draft: ConversationDraft, for conversationID: String) {
        loadIfNeeded()
        if draft.isEmpty { drafts.removeValue(forKey: conversationID) } else { drafts[conversationID] = draft }
        scheduleSave()
    }

    func clear(_ conversationID: String) {
        loadIfNeeded(); drafts.removeValue(forKey: conversationID); scheduleSave()
    }

    func flushNow() {
        saveTask?.cancel(); saveTask = nil; write()
    }

    private func loadIfNeeded() {
        guard !loaded else { return }; loaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: ConversationDraft].self, from: data) else { return }
        drafts = decoded
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self?.write()
        }
    }

    private func write() {
        guard let data = try? JSONEncoder().encode(drafts) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
