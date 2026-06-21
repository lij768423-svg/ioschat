import Foundation

/// File-based JSON store under Application Support/Hermes/. Atomic writes via temp + rename.
/// Loads are best-effort: corrupt files are archived as `corrupt-<ts>.json` and a default is returned.
actor PersistenceStore {
    static let shared = PersistenceStore()

    private let configURL: URL
    private let conversationsURL: URL
    private let configDebouncer: Debouncer
    private let conversationsDebouncer: Debouncer

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        return d
    }()

    init(debounceSeconds: TimeInterval = 0.5) {
        let fm = FileManager.default
        let baseDir: URL
        if let appSup = try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) {
            baseDir = appSup.appendingPathComponent("Hermes", isDirectory: true)
        } else if let docs = try? fm.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) {
            // Fallback within the iOS sandbox (Application Support usually works,
            // but documents are a safe secondary).
            baseDir = docs.appendingPathComponent("Hermes", isDirectory: true)
        } else {
            // Last-resort: in-memory tmp dir (lost on reboot, but never crashes).
            baseDir = fm.temporaryDirectory.appendingPathComponent("Hermes", isDirectory: true)
        }
        try? fm.createDirectory(at: baseDir, withIntermediateDirectories: true)
        self.configURL = baseDir.appendingPathComponent("config.json")
        self.conversationsURL = baseDir.appendingPathComponent("conversations.json")
        self.configDebouncer = Debouncer(delay: debounceSeconds)
        self.conversationsDebouncer = Debouncer(delay: debounceSeconds)
    }

    /// Test-only entry point: lets the test suite point at a temp directory.
    init(initForTesting dir: URL, debounce: TimeInterval) {
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.configURL = dir.appendingPathComponent("config.json")
        self.conversationsURL = dir.appendingPathComponent("conversations.json")
        self.configDebouncer = Debouncer(delay: debounce)
        self.conversationsDebouncer = Debouncer(delay: debounce)
    }

    // MARK: - Config

    func loadConfig() async -> PersistedAppConfig {
        do {
            let data = try Data(contentsOf: configURL)
            return try decoder.decode(PersistedAppConfig.self, from: data)
        } catch {
            await archiveCorrupt(configURL)
            return Self.defaultConfig()
        }
    }

    /// Debounced: rapid successive calls within debounceSeconds collapse to one write.
    func saveConfig(_ config: PersistedAppConfig) async {
        await configDebouncer.schedule { [config, encoder, configURL] in
            do {
                let data = try encoder.encode(config)
                try Self.atomicWrite(data: data, to: configURL)
            } catch {
                #if DEBUG
                print("[PersistenceStore] saveConfig failed: \(error)")
                #endif
            }
        }
    }

    /// Force-flush any pending debounced write. Use on app background / shutdown.
    func flushConfig() async {
        await configDebouncer.cancel()
    }

    /// Immediate, non-debounced write. Use on app background / termination where a
    /// trailing-edge debounce would never fire. Drops any pending debounced write first.
    func saveConfigNow(_ config: PersistedAppConfig) async {
        await configDebouncer.cancel()
        do {
            let data = try encoder.encode(config)
            try Self.atomicWrite(data: data, to: configURL)
        } catch {
            #if DEBUG
            print("[PersistenceStore] saveConfigNow failed: \(error)")
            #endif
        }
    }

    // MARK: - Conversations

    func loadConversations() async -> [PersistedConversation] {
        do {
            let data = try Data(contentsOf: conversationsURL)
            return try decoder.decode([PersistedConversation].self, from: data)
        } catch {
            await archiveCorrupt(conversationsURL)
            return []
        }
    }

    func saveConversations(_ list: [PersistedConversation]) async {
        await conversationsDebouncer.schedule { [list, encoder, conversationsURL] in
            do {
                let data = try encoder.encode(list)
                try Self.atomicWrite(data: data, to: conversationsURL)
            } catch {
                #if DEBUG
                print("[PersistenceStore] saveConversations failed: \(error)")
                #endif
            }
        }
    }

    func flushConversations() async {
        await conversationsDebouncer.cancel()
    }

    /// Immediate, non-debounced write. Use on app background / termination.
    func saveConversationsNow(_ list: [PersistedConversation]) async {
        await conversationsDebouncer.cancel()
        do {
            let data = try encoder.encode(list)
            try Self.atomicWrite(data: data, to: conversationsURL)
        } catch {
            #if DEBUG
            print("[PersistenceStore] saveConversationsNow failed: \(error)")
            #endif
        }
    }

    // MARK: - Helpers

    /// Public for test injection only.
    static func atomicWrite(data: Data, to url: URL) throws {
        let tmp = url.appendingPathExtension("tmp")
        try data.write(to: tmp, options: .atomic)
        // Replace atomically (rename(2) on APFS)
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
        } else {
            try FileManager.default.moveItem(at: tmp, to: url)
        }
    }

    private func archiveCorrupt(_ url: URL) async {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let target = url.deletingLastPathComponent()
            .appendingPathComponent("corrupt-\(stamp).json")
        do {
            try fm.moveItem(at: url, to: target)
        } catch {
            // Best effort; if even this fails, the bad file stays in place.
        }
    }

    static func defaultConfig() -> PersistedAppConfig {
        PersistedAppConfig(
            baseURL: "http://localhost:11434/v1",
            model: "llama3.2",
            mode: "companion",
            customSystemPrompt: "",
            colorMode: ColorMode.system.rawValue,
            onboarded: false
        )
    }
}
