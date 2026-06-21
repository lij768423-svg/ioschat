import XCTest
@testable import Hermes

final class PersistenceStoreTests: XCTestCase {
    var store: PersistenceStore!
    var tempDir: URL!

    override func setUp() async throws {
        try await super.setUp()
        // Use a unique sub-directory under tmp so tests don't collide.
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HermesTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        // Use the testing initializer that points at our temp dir
        store = PersistenceStore(initForTesting: tempDir, debounce: 0.05)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: tempDir)
        try await super.tearDown()
    }

    func test_loadConfig_defaultWhenNoFile() async {
        let cfg = await store.loadConfig()
        XCTAssertEqual(cfg.baseURL, "http://localhost:11434/v1")
        XCTAssertEqual(cfg.model, "llama3.2")
        XCTAssertEqual(cfg.onboarded, false)
    }

    func test_configRoundTrip() async throws {
        var cfg = await store.loadConfig()
        cfg.model = "gpt-4o"
        cfg.baseURL = "https://api.example.com/v1"
        cfg.onboarded = true
        cfg.colorMode = "dark"
        await store.saveConfig(cfg)
        try await Task.sleep(nanoseconds: 200_000_000)  // > debounce
        let reloaded = await store.loadConfig()
        XCTAssertEqual(reloaded.model, "gpt-4o")
        XCTAssertEqual(reloaded.baseURL, "https://api.example.com/v1")
        XCTAssertEqual(reloaded.onboarded, true)
        XCTAssertEqual(reloaded.colorMode, "dark")
    }

    func test_corruptConfig_archivedAndDefaultReturned() async throws {
        let url = tempDir.appendingPathComponent("config.json")
        try Data("not json {".utf8).write(to: url)
        let archived = tempDir.appendingPathComponent("corrupt-test.json")
        try? FileManager.default.removeItem(at: archived)

        let cfg = await store.loadConfig()
        XCTAssertEqual(cfg.model, "llama3.2", "should return default for corrupt file")
        // Corrupt file should have been moved aside
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path),
                       "corrupt file should be moved")
        let entries = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
        XCTAssertTrue(entries.contains(where: { $0.hasPrefix("corrupt-") }),
                      "a corrupt-<ts>.json should exist")
    }

    func test_conversationsRoundTrip() async throws {
        let now = Date()
        let conv = PersistedConversation(
            id: "c_1",
            title: "测试会话",
            model: "llama3.2",
            systemPrompt: "",
            messages: [
                PersistedMessage(
                    id: "m_1", role: "user", content: "你好",
                    status: "completed", phase: nil,
                    citations: [], createdAtMs: Int64(now.timeIntervalSince1970 * 1000)
                ),
                PersistedMessage(
                    id: "m_2", role: "assistant", content: "你好,我是 Hermes",
                    status: "completed", phase: nil,
                    citations: [], createdAtMs: Int64(now.timeIntervalSince1970 * 1000)
                )
            ],
            createdAtMs: Int64(now.timeIntervalSince1970 * 1000),
            updatedAtMs: Int64(now.timeIntervalSince1970 * 1000),
            pinned: false,
            autoTitleGenerated: true
        )
        await store.saveConversations([conv])
        try await Task.sleep(nanoseconds: 200_000_000)
        let reloaded = await store.loadConversations()
        XCTAssertEqual(reloaded.count, 1)
        XCTAssertEqual(reloaded[0].id, "c_1")
        XCTAssertEqual(reloaded[0].messages.count, 2)
        XCTAssertEqual(reloaded[0].messages[1].content, "你好,我是 Hermes")
    }

    func test_conversationsEmptyWhenNoFile() async {
        let list = await store.loadConversations()
        XCTAssertEqual(list.count, 0)
    }

    func test_debounce_collapses_burst_writes() async throws {
        // Issue 5 rapid saves; only the last value should land.
        for i in 0..<5 {
            var cfg = await store.loadConfig()
            cfg.model = "m-\(i)"
            await store.saveConfig(cfg)
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        let cfg = await store.loadConfig()
        XCTAssertEqual(cfg.model, "m-4", "trailing debounce should keep the last value")
    }
}
