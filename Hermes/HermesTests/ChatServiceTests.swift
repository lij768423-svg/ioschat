import XCTest
@testable import Hermes

// MARK: - Test doubles

/// Pretends to be a network stream. Each call to `streamChat` advances a cursor
/// through `scriptedBatches`, exhausting one batch per stream. The last batch is
/// reused if more calls than batches are made.
final class StubLLM: LLMStreaming, @unchecked Sendable {
    private let scriptedBatches: [[SseEvent]]
    let scriptedError: Error?
    /// Tracks how many times streamChat was called.
    private(set) var callCount = 0
    private let lock = NSLock()

    init(scriptedBatches: [[SseEvent]], error: Error? = nil) {
        self.scriptedBatches = scriptedBatches
        self.scriptedError = error
    }

    /// Convenience initializer for single-batch tests.
    convenience init(scriptedEvents: [SseEvent], error: Error? = nil) {
        self.init(scriptedBatches: [scriptedEvents], error: error)
    }

    func streamChat(
        config: AppConfig,
        apiKey: String?,
        history: [Message]
    ) throws -> AsyncThrowingStream<SseEvent, Error> {
        lock.lock()
        callCount += 1
        let idx = min(callCount - 1, scriptedBatches.count - 1)
        let events = scriptedBatches[idx]
        lock.unlock()

        let scriptedError = scriptedError
        return AsyncThrowingStream { continuation in
            let task = Task {
                for ev in events {
                    if Task.isCancelled { break }
                    continuation.yield(ev)
                    try? await Task.sleep(nanoseconds: 5_000_000)
                }
                if let err = scriptedError {
                    continuation.finish(throwing: err)
                } else {
                    continuation.finish()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// In-memory persistence so tests don't touch disk.
final class InMemoryPersistence: ConversationPersisting, @unchecked Sendable {
    private(set) var configSnapshots: [PersistedAppConfig] = []
    private(set) var conversationsSnapshots: [[PersistedConversation]] = []
    private var storedConfig = PersistedAppConfig(
        baseURL: "http://stub/v1",
        model: "stub-model",
        mode: "companion",
        customSystemPrompt: "",
        colorMode: "system",
        onboarded: true
    )
    private var storedConversations: [PersistedConversation] = []

    func loadConfig() async -> PersistedAppConfig { storedConfig }
    func saveConfig(_ config: PersistedAppConfig) async {
        configSnapshots.append(config)
        storedConfig = config
    }
    func loadConversations() async -> [PersistedConversation] { storedConversations }
    func saveConversations(_ list: [PersistedConversation]) async {
        conversationsSnapshots.append(list)
        storedConversations = list
    }
}

// MARK: - Tests

final class ChatServiceTests: XCTestCase {

    @MainActor
    private func makeService(stub: StubLLM, persistence: InMemoryPersistence) -> ChatService {
        ChatService(api: stub, persistence: persistence, apiKeyProvider: { "stub-key" })
    }

    @MainActor
    func test_bootstrap_createsBlankConversationWhenEmpty() async {
        let stub = StubLLM(scriptedEvents: [])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        let convs = await svc.currentConversations()
        XCTAssertEqual(convs.count, 1)
        XCTAssertEqual(convs[0].title, "新对话")
    }

    @MainActor
    func test_sendMessage_appendsUserAndAssistantStub() async {
        let stub = StubLLM(scriptedBatches: [[
            .chunk("hi"), .chunk(" there"), .done
        ]])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        await svc.sendMessage("hello")
        try? await Task.sleep(nanoseconds: 200_000_000)
        let convs = await svc.currentConversations()
        XCTAssertEqual(convs[0].messages.count, 2)
        XCTAssertEqual(convs[0].messages[0].role, .user)
        XCTAssertEqual(convs[0].messages[0].content, "hello")
        XCTAssertEqual(convs[0].messages[1].role, .assistant)
        XCTAssertEqual(convs[0].messages[1].content, "hi there")
        XCTAssertEqual(convs[0].messages[1].status, .completed)
    }

    @MainActor
    func test_sendMessage_emptyTextDoesNothing() async {
        let stub = StubLLM(scriptedEvents: [])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        let beforeCount = await svc.currentConversations().first?.messages.count ?? 0
        await svc.sendMessage("   \n  ")
        try? await Task.sleep(nanoseconds: 100_000_000)
        let afterCount = await svc.currentConversations().first?.messages.count ?? 0
        XCTAssertEqual(beforeCount, afterCount)
        XCTAssertEqual(stub.callCount, 0)
    }

    @MainActor
    func test_cancelStream_marksMessageStopped() async {
        // Long stream so we can cancel mid-flight
        var events: [SseEvent] = []
        for _ in 0..<500 {
            events.append(.chunk("x"))
        }
        events.append(.done)
        let stub = StubLLM(scriptedEvents: events)
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        await svc.sendMessage("hi")
        try? await Task.sleep(nanoseconds: 50_000_000)  // let some chunks arrive
        await svc.cancelStream()
        try? await Task.sleep(nanoseconds: 150_000_000)
        let convs = await svc.currentConversations()
        let assistant = convs[0].messages.last
        XCTAssertEqual(assistant?.status, .stopped)
        XCTAssertFalse(assistant?.content.isEmpty ?? true)
    }

    @MainActor
    func test_errorFromStream_marksFailed() async {
        struct FakeError: LocalizedError {
            var errorDescription: String? { "boom" }
        }
        let stub = StubLLM(scriptedBatches: [[
            .chunk("par"), .chunk("tial")
        ]], error: FakeError())
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()

        var captured: [ChatEvent] = []
        await svc.setEventHandler { event in captured.append(event) }

        await svc.sendMessage("hi")
        try? await Task.sleep(nanoseconds: 200_000_000)
        let convs = await svc.currentConversations()
        let assistant = convs[0].messages.last
        XCTAssertEqual(assistant?.status, .failed)
        XCTAssertTrue(assistant?.content.contains("生成失败") ?? false)
        XCTAssertTrue(captured.contains(where: {
            if case .error = $0 { return true } else { return false }
        }))
    }

    @MainActor
    func test_newConversation_appendsAndSelects() async {
        let stub = StubLLM(scriptedEvents: [])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        let initialCount = await svc.currentConversations().count
        await svc.newConversation()
        let afterCount = await svc.currentConversations().count
        XCTAssertEqual(afterCount, initialCount + 1)
    }

    @MainActor
    func test_editAndResend_truncatesAndRestreams() async {
        let stub = StubLLM(scriptedBatches: [
            [.chunk("first"), .done],
            [.chunk("second"), .done]
        ])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        await svc.sendMessage("hi")
        try? await Task.sleep(nanoseconds: 200_000_000)
        let before = await svc.currentConversations()
        let userMsgId = before[0].messages.first { $0.role == .user }!.id

        await svc.editAndResend(messageId: userMsgId, newText: "edited")
        try? await Task.sleep(nanoseconds: 200_000_000)
        let after = await svc.currentConversations()
        XCTAssertEqual(after[0].messages.count, 2)
        XCTAssertEqual(after[0].messages[0].content, "edited")
        XCTAssertEqual(after[0].messages[1].content, "second")
        XCTAssertEqual(stub.callCount, 2)
    }

    @MainActor
    func test_deleteMessage_removesIt() async {
        let stub = StubLLM(scriptedBatches: [[.chunk("hi"), .done]])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        await svc.sendMessage("hello")
        try? await Task.sleep(nanoseconds: 200_000_000)
        let before = await svc.currentConversations()
        let assistantId = before[0].messages.last!.id
        await svc.deleteMessage(assistantId)
        let after = await svc.currentConversations()
        XCTAssertEqual(after[0].messages.count, 1)
        XCTAssertFalse(after[0].messages.contains { $0.id == assistantId })
    }

    @MainActor
    func test_continueGenerate_appendsContinuation() async {
        // First reply gets stopped mid-flight; continue appends a second assistant message.
        var longBatch: [SseEvent] = []
        for _ in 0..<300 { longBatch.append(.chunk("a")) }
        let stub = StubLLM(scriptedBatches: [longBatch, [.chunk("more"), .done]])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        await svc.sendMessage("hi")
        try? await Task.sleep(nanoseconds: 50_000_000)
        await svc.cancelStream()
        try? await Task.sleep(nanoseconds: 100_000_000)
        let stopped = await svc.currentConversations()
        let halfId = stopped[0].messages.last!.id
        XCTAssertEqual(stopped[0].messages.last?.status, .stopped)

        await svc.continueGenerate(messageId: halfId)
        try? await Task.sleep(nanoseconds: 200_000_000)
        let after = await svc.currentConversations()
        // user + half assistant + new continuation assistant
        XCTAssertEqual(after[0].messages.count, 3)
        XCTAssertEqual(after[0].messages.last?.content, "more")
        XCTAssertEqual(stub.callCount, 2)
    }

    @MainActor
    func test_phaseEvent_setsMessagePhase() async {
        let stub = StubLLM(scriptedBatches: [[
            .phase("检索"), .chunk("answer"), .done
        ]])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        await svc.sendMessage("hi")
        try? await Task.sleep(nanoseconds: 200_000_000)
        let convs = await svc.currentConversations()
        let assistant = convs[0].messages.last
        // Phase is surfaced on the message rather than dropped.
        XCTAssertEqual(assistant?.phase, "检索")
        XCTAssertEqual(assistant?.content, "answer")
        XCTAssertEqual(assistant?.status, .completed)
    }

    @MainActor
    func test_flushNow_writesImmediately() async {
        let stub = StubLLM(scriptedBatches: [[.chunk("hi"), .done]])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        await svc.sendMessage("hello")
        try? await Task.sleep(nanoseconds: 200_000_000)
        await svc.flushNow()
        // The latest snapshot persisted contains the user message.
        let last = persistence.conversationsSnapshots.last
        XCTAssertEqual(last?.first?.messages.first?.content, "hello")
    }

    @MainActor
    func test_regenerate_truncatesAndRestreams() async {
        // First batch: emits "old". Second batch: emits "new".
        let stub = StubLLM(scriptedBatches: [
            [.chunk("old"), .done],
            [.chunk("new"), .done]
        ])
        let persistence = InMemoryPersistence()
        let svc = makeService(stub: stub, persistence: persistence)
        await svc.bootstrap()
        await svc.sendMessage("hi")
        try? await Task.sleep(nanoseconds: 200_000_000)
        let before = await svc.currentConversations()
        XCTAssertEqual(before[0].messages.last?.content, "old")

        let msgId = before[0].messages.last!.id
        await svc.regenerate(messageId: msgId)
        try? await Task.sleep(nanoseconds: 200_000_000)
        let after = await svc.currentConversations()
        XCTAssertEqual(after[0].messages.last?.content, "new")
        // Still 2 messages (user + 1 assistant) — the old reply was truncated.
        XCTAssertEqual(after[0].messages.count, 2)
        XCTAssertEqual(stub.callCount, 2)
    }
}