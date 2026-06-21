import Foundation

/// Builds the JSON body for POST /v1/chat/completions.
/// Stage 2 will switch on `mode` for different system prompts; MVP ships the system prompt as-is.
enum RequestBuilder {
    static func buildSystemPrompt(config: AppConfig) -> String {
        var parts = [
            "你是 Hermes，一名面向中文用户的个人 AI 助手。",
            "请用简体中文直接、克制地回答。"
        ]
        let modePrompts = [
            "companion": "当前模式：日常陪伴。请用温暖、耐心、口语化的语气回应。",
            "quick": "当前模式：快速问答。请直接给出结论，控制在 3 句以内。",
            "deep": "当前模式：深度思考。请多角度分析，必要时列点；不要轻易下结论。",
            "coder": "当前模式：编程助手。优先用代码回答，注明语言版本；可附简短解释。",
            "tutor": "当前模式：学习辅导。用苏格拉底式提问引导，不要直接给答案。"
        ]
        if let prompt = modePrompts[config.mode] {
            parts.append(prompt)
        }
        if config.autoWebSearch {
            parts.append("当前已开启自动联网：优先使用检索信息回答；引用处标注 [N]；不要编造来源。")
        }
        if config.renderMarkdown || config.recognizeLatex {
            parts.append("数学公式请使用标准 LaTeX：行内公式必须用 $...$ 包裹，独立公式必须用 $$...$$ 包裹；不要裸写带 ^ 或 _ 的公式。")
        }
        appendSection("用户自定义规则", value: config.customSystemPrompt, to: &parts)
        appendSection("用户画像（仅用于更贴合地回答，不要主动复述）", value: config.userProfile, to: &parts)
        appendSection("长期记忆（必要时参考）", value: config.longTermMemory, to: &parts)
        appendSection("用户笔记（仅在相关问题中参考）", value: config.notes, to: &parts)
        parts.append("单次回复最多进行 \(config.maxToolRounds) 轮工具调用；达到上限时停止并说明当前结果。")
        return parts.joined(separator: "\n\n")
    }

    private static func appendSection(_ title: String, value: String, to parts: inout [String]) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append("\(title)：\n\(trimmed)") }
    }

    /// Convert a [Conversation] history into the OpenAI-compatible `messages` array.
    /// Stage 2 hook: `content` may become `[ContentPart]` to support image attachments.
    static func toOpenAiMessages(
        systemPrompt: String,
        history: [Message]
    ) -> [OpenAIMessage] {
        var out: [OpenAIMessage] = []
        if !systemPrompt.isEmpty {
            out.append(.init(role: "system", content: .text(systemPrompt)))
        }
        let activeAttachmentIndex: Int? = {
            guard let last = history.indices.last,
                  history[last].role == .user,
                  !history[last].attachments.isEmpty else { return nil }
            return last
        }()
        for (index, m) in history.enumerated() {
            guard m.role == .user, !m.attachments.isEmpty else {
                out.append(.init(role: m.role.rawValue, content: .text(m.content)))
                continue
            }
            // Only the active user turn carries binary image data. Re-sending
            // historical base64 images eventually makes the request exceed 413.
            guard index == activeAttachmentIndex else {
                let historicalText = m.content.isEmpty ? "（此前发送了一张图片）" : m.content
                out.append(.init(role: "user", content: .text(historicalText)))
                continue
            }
            var parts: [OpenAIContentPart] = []
            if !m.content.isEmpty {
                parts.append(.text(m.content))
            } else if m.attachments.contains(where: { $0.type == .image }) {
                // Hermes agent identifies the active user turn from a text part.
                // Keep pure-image sends valid while still attaching every image.
                parts.append(.text("请查看并分析这张图片。"))
            }
            for attachment in m.attachments {
                switch attachment.type {
                case .image where !attachment.base64.isEmpty:
                    parts.append(.imageURL("data:\(attachment.mimeType);base64,\(attachment.base64)"))
                case .file where !attachment.textContent.isEmpty:
                    parts.append(.text("文件 \(attachment.fileName)：\n\(attachment.textContent)"))
                default:
                    continue
                }
            }
            out.append(.init(role: m.role.rawValue, content: .parts(parts)))
        }
        return out
    }

    static func makeBody(
        config: AppConfig,
        history: [Message],
        stream: Bool = true
    ) throws -> Data {
        let messages = toOpenAiMessages(
            systemPrompt: buildSystemPrompt(config: config),
            history: history
        )
        let body = OpenAIRequestBody(
            model: config.model,
            messages: messages,
            stream: stream,
            temperature: config.temperature,
            topP: config.topP,
            maxTokens: config.maxOutputTokens > 0 ? config.maxOutputTokens : nil
        )
        return try JSONEncoder().encode(body)
    }
}

struct OpenAIRequestBody: Encodable, Sendable {
    let model: String
    let messages: [OpenAIMessage]
    let stream: Bool
    let temperature: Double?
    let topP: Double?
    let maxTokens: Int?

    enum CodingKeys: String, CodingKey {
        case model, messages, stream, temperature
        case topP = "top_p"
        case maxTokens = "max_tokens"
    }
}

struct OpenAIMessage: Encodable, Sendable {
    let role: String
    let content: OpenAIMessageContent
}

enum OpenAIMessageContent: Encodable, Sendable {
    case text(String)
    case parts([OpenAIContentPart])

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let text): try container.encode(text)
        case .parts(let parts): try container.encode(parts)
        }
    }
}

struct OpenAIContentPart: Encodable, Sendable {
    let type: String
    let text: String?
    let imageURL: ImageURL?

    struct ImageURL: Encodable, Sendable { let url: String }

    static func text(_ value: String) -> Self {
        .init(type: "text", text: value, imageURL: nil)
    }

    static func imageURL(_ value: String) -> Self {
        .init(type: "image_url", text: nil, imageURL: .init(url: value))
    }

    enum CodingKeys: String, CodingKey {
        case type, text
        case imageURL = "image_url"
    }
}
