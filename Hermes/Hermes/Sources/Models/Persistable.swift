import Foundation

// MARK: - DTOs (no @Observable; pure Codable)

// Persisted shape mirrors @Observable live model fields, minus the runtime-only ones
// (e.g. `streamingMessageId`, `isStreaming` getter, `snippet` derived).

struct PersistedAppConfig: Codable, Sendable {
    var baseURL: String
    var model: String
    var mode: String
    var customSystemPrompt: String
    var colorMode: String
    var onboarded: Bool
    var temperature: Double = 0.7
    var topP: Double = 1.0
    var maxOutputTokens: Int = 0
    var enableStream: Bool = true
    var renderMarkdown: Bool = true
    var recognizeLatex: Bool = false
    var autoWebSearch: Bool = false
    var maxToolRounds: Int = 10
    var userProfile: String = ""
    var longTermMemory: String = ""
    var notes: String = ""
    var connectTimeoutMs: Int = 15_000
    var firstDataTimeoutMs: Int = 45_000
    var streamIdleTimeoutMs: Int = 180_000
    var fontScale: Double = 1.0

    static let currentSchemaVersion = 2
    var schemaVersion: Int = PersistedAppConfig.currentSchemaVersion

    static func from(_ live: AppConfig) -> PersistedAppConfig {
        PersistedAppConfig(
            baseURL: live.baseURL,
            model: live.model,
            mode: live.mode,
            customSystemPrompt: live.customSystemPrompt,
            colorMode: live.colorMode.rawValue,
            onboarded: live.onboarded,
            temperature: live.temperature,
            topP: live.topP,
            maxOutputTokens: live.maxOutputTokens,
            enableStream: live.enableStream,
            renderMarkdown: live.renderMarkdown,
            recognizeLatex: live.recognizeLatex,
            autoWebSearch: live.autoWebSearch,
            maxToolRounds: live.maxToolRounds,
            userProfile: live.userProfile,
            longTermMemory: live.longTermMemory,
            notes: live.notes,
            connectTimeoutMs: live.connectTimeoutMs,
            firstDataTimeoutMs: live.firstDataTimeoutMs,
            streamIdleTimeoutMs: live.streamIdleTimeoutMs,
            fontScale: live.fontScale
        )
    }

    func revive() -> AppConfig {
        AppConfig(
            baseURL: baseURL,
            model: model,
            mode: mode,
            customSystemPrompt: customSystemPrompt,
            temperature: temperature,
            topP: topP,
            maxOutputTokens: maxOutputTokens,
            enableStream: enableStream,
            renderMarkdown: renderMarkdown,
            recognizeLatex: recognizeLatex,
            autoWebSearch: autoWebSearch,
            maxToolRounds: maxToolRounds,
            userProfile: userProfile,
            longTermMemory: longTermMemory,
            notes: notes,
            connectTimeoutMs: connectTimeoutMs,
            firstDataTimeoutMs: firstDataTimeoutMs,
            streamIdleTimeoutMs: streamIdleTimeoutMs,
            fontScale: fontScale,
            colorMode: ColorMode(rawValue: colorMode) ?? .system,
            onboarded: onboarded
        )
    }

    private enum CodingKeys: String, CodingKey {
        case baseURL, model, mode, customSystemPrompt, colorMode, onboarded, schemaVersion
        case temperature, topP, maxOutputTokens, enableStream, renderMarkdown, recognizeLatex
        case autoWebSearch, maxToolRounds, userProfile, longTermMemory, notes
        case connectTimeoutMs, firstDataTimeoutMs, streamIdleTimeoutMs, fontScale
    }

    init(
        baseURL: String,
        model: String,
        mode: String,
        customSystemPrompt: String,
        colorMode: String,
        onboarded: Bool,
        temperature: Double = 0.7,
        topP: Double = 1.0,
        maxOutputTokens: Int = 0,
        enableStream: Bool = true,
        renderMarkdown: Bool = true,
        recognizeLatex: Bool = false,
        autoWebSearch: Bool = false,
        maxToolRounds: Int = 10,
        userProfile: String = "",
        longTermMemory: String = "",
        notes: String = "",
        connectTimeoutMs: Int = 15_000,
        firstDataTimeoutMs: Int = 45_000,
        streamIdleTimeoutMs: Int = 180_000,
        fontScale: Double = 1.0,
        schemaVersion: Int = PersistedAppConfig.currentSchemaVersion
    ) {
        self.baseURL = baseURL
        self.model = model
        self.mode = mode
        self.customSystemPrompt = customSystemPrompt
        self.colorMode = colorMode
        self.onboarded = onboarded
        self.temperature = temperature
        self.topP = topP
        self.maxOutputTokens = maxOutputTokens
        self.enableStream = enableStream
        self.renderMarkdown = renderMarkdown
        self.recognizeLatex = recognizeLatex
        self.autoWebSearch = autoWebSearch
        self.maxToolRounds = maxToolRounds
        self.userProfile = userProfile
        self.longTermMemory = longTermMemory
        self.notes = notes
        self.connectTimeoutMs = connectTimeoutMs
        self.firstDataTimeoutMs = firstDataTimeoutMs
        self.streamIdleTimeoutMs = streamIdleTimeoutMs
        self.fontScale = fontScale
        self.schemaVersion = schemaVersion
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        baseURL = try c.decode(String.self, forKey: .baseURL)
        model = try c.decode(String.self, forKey: .model)
        mode = try c.decodeIfPresent(String.self, forKey: .mode) ?? "companion"
        customSystemPrompt = try c.decodeIfPresent(String.self, forKey: .customSystemPrompt) ?? ""
        colorMode = try c.decodeIfPresent(String.self, forKey: .colorMode) ?? ColorMode.system.rawValue
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        temperature = try c.decodeIfPresent(Double.self, forKey: .temperature) ?? 0.7
        topP = try c.decodeIfPresent(Double.self, forKey: .topP) ?? 1.0
        maxOutputTokens = try c.decodeIfPresent(Int.self, forKey: .maxOutputTokens) ?? 0
        enableStream = try c.decodeIfPresent(Bool.self, forKey: .enableStream) ?? true
        renderMarkdown = try c.decodeIfPresent(Bool.self, forKey: .renderMarkdown) ?? true
        recognizeLatex = try c.decodeIfPresent(Bool.self, forKey: .recognizeLatex) ?? false
        autoWebSearch = try c.decodeIfPresent(Bool.self, forKey: .autoWebSearch) ?? false
        maxToolRounds = try c.decodeIfPresent(Int.self, forKey: .maxToolRounds) ?? 10
        userProfile = try c.decodeIfPresent(String.self, forKey: .userProfile) ?? ""
        longTermMemory = try c.decodeIfPresent(String.self, forKey: .longTermMemory) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        connectTimeoutMs = try c.decodeIfPresent(Int.self, forKey: .connectTimeoutMs) ?? 15_000
        firstDataTimeoutMs = try c.decodeIfPresent(Int.self, forKey: .firstDataTimeoutMs) ?? 45_000
        streamIdleTimeoutMs = try c.decodeIfPresent(Int.self, forKey: .streamIdleTimeoutMs) ?? 180_000
        fontScale = try c.decodeIfPresent(Double.self, forKey: .fontScale) ?? 1.0
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
    }
}

struct PersistedConversation: Codable, Sendable {
    var id: String
    var title: String
    var model: String
    var systemPrompt: String
    var messages: [PersistedMessage]
    var createdAtMs: Int64
    var updatedAtMs: Int64
    var pinned: Bool
    var autoTitleGenerated: Bool

    static func from(_ live: Conversation) -> PersistedConversation {
        PersistedConversation(
            id: live.id,
            title: live.title,
            model: live.model,
            systemPrompt: live.systemPrompt,
            messages: live.messages.map(PersistedMessage.from),
            createdAtMs: Int64(live.createdAt.timeIntervalSince1970 * 1000),
            updatedAtMs: Int64(live.updatedAt.timeIntervalSince1970 * 1000),
            pinned: live.pinned,
            autoTitleGenerated: live.autoTitleGenerated
        )
    }

    func revive() -> Conversation {
        Conversation(
            title: title,
            model: model,
            systemPrompt: systemPrompt,
            messages: messages.map { $0.revive() },
            createdAt: Date(timeIntervalSince1970: TimeInterval(createdAtMs) / 1000),
            updatedAt: Date(timeIntervalSince1970: TimeInterval(updatedAtMs) / 1000),
            pinned: pinned,
            autoTitleGenerated: autoTitleGenerated,
            id: id
        )
    }
}

struct PersistedMessage: Codable, Sendable {
    var id: String
    var role: String
    var content: String
    var status: String
    var phase: String?
    var citations: [Citation]
    var images: [HermesImageItem] = []
    var attachments: [Attachment] = []
    var createdAtMs: Int64

    static func from(_ live: Message) -> PersistedMessage {
        PersistedMessage(
            id: live.id,
            role: live.role.rawValue,
            content: live.content,
            status: live.status.rawValue,
            phase: live.phase,
            citations: live.citations,
            images: live.images,
            attachments: live.attachments,
            createdAtMs: Int64(live.createdAt.timeIntervalSince1970 * 1000)
        )
    }

    func revive() -> Message {
        Message(
            role: ChatRole(rawValue: role) ?? .user,
            content: content,
            status: MessageStatus(rawValue: status) ?? .completed,
            phase: phase,
            citations: citations,
            images: images,
            attachments: attachments,
            createdAt: Date(timeIntervalSince1970: TimeInterval(createdAtMs) / 1000),
            id: id
        )
    }

    private enum CodingKeys: String, CodingKey { case id, role, content, status, phase, citations, images, attachments, createdAtMs }

    init(id: String, role: String, content: String, status: String, phase: String?, citations: [Citation], images: [HermesImageItem] = [], attachments: [Attachment] = [], createdAtMs: Int64) {
        self.id = id; self.role = role; self.content = content; self.status = status
        self.phase = phase; self.citations = citations; self.images = images
        self.attachments = attachments; self.createdAtMs = createdAtMs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        role = try c.decode(String.self, forKey: .role)
        content = try c.decode(String.self, forKey: .content)
        status = try c.decode(String.self, forKey: .status)
        phase = try c.decodeIfPresent(String.self, forKey: .phase)
        citations = try c.decodeIfPresent([Citation].self, forKey: .citations) ?? []
        images = try c.decodeIfPresent([HermesImageItem].self, forKey: .images) ?? []
        attachments = try c.decodeIfPresent([Attachment].self, forKey: .attachments) ?? []
        createdAtMs = try c.decode(Int64.self, forKey: .createdAtMs)
    }
}
