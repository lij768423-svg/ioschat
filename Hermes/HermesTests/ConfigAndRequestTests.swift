import XCTest
@testable import Hermes

final class ConfigAndRequestTests: XCTestCase {
    func test_historyKeepsPendingUserButDropsStreamingAssistantStub() {
        let user = Message(role: .user, content: "你好", status: .pending)
        let stub = Message(role: .assistant, content: "", status: .streaming)
        let history = HistoryBuilder.buildHistory(from: [user, stub])
        XCTAssertEqual(history.map(\.id), [user.id])
    }

    func test_v1ConfigDecodesWithPhase3Defaults() throws {
        let json = #"{"baseURL":"https://example.com/v1","model":"old","mode":"quick","customSystemPrompt":"","colorMode":"system","onboarded":true,"schemaVersion":1}"#.data(using: .utf8)!
        let persisted = try JSONDecoder().decode(PersistedAppConfig.self, from: json)
        let live = persisted.revive()

        XCTAssertEqual(persisted.schemaVersion, 1)
        XCTAssertEqual(live.temperature, 0.7)
        XCTAssertEqual(live.topP, 1.0)
        XCTAssertEqual(live.maxOutputTokens, 0)
        XCTAssertTrue(live.enableStream)
        XCTAssertTrue(live.renderMarkdown)
        XCTAssertEqual(live.maxToolRounds, 10)
        XCTAssertEqual(live.fontScale, 1.0)
    }

    func test_requestBodyEncodesGenerationParameters() throws {
        let config = AppConfig(model: "test-model", temperature: 0.35, topP: 0.8, maxOutputTokens: 2048)
        let data = try RequestBuilder.makeBody(config: config, history: [Message(role: .user, content: "hi")])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(json["temperature"] as? Double, 0.35)
        XCTAssertEqual(json["top_p"] as? Double, 0.8)
        XCTAssertEqual(json["max_tokens"] as? Int, 2048)
        XCTAssertEqual(json["stream"] as? Bool, true)
    }

    func test_multimodalUserMessageEncodesTextAndDataURL() throws {
        let attachment = Attachment(type: .image, fileName: "tiny.png", mimeType: "image/png", base64: "AQID")
        let message = Message(role: .user, content: "看图", status: .completed, attachments: [attachment])
        let data = try RequestBuilder.makeBody(config: AppConfig(), history: [message])
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let messages = try XCTUnwrap(root["messages"] as? [[String: Any]])
        let content = try XCTUnwrap(messages.last?["content"] as? [[String: Any]])
        XCTAssertEqual(content.first?["text"] as? String, "看图")
        XCTAssertEqual((content.last?["image_url"] as? [String: Any])?["url"] as? String, "data:image/png;base64,AQID")
    }

    func test_pureImageMessageAddsTextPartForHermesAgent() throws {
        let attachment = Attachment(type: .image, fileName: "tiny.jpg", mimeType: "image/jpeg", base64: "AQID")
        let message = Message(role: .user, content: "", status: .completed, attachments: [attachment])
        let data = try RequestBuilder.makeBody(config: AppConfig(), history: [message])
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let messages = try XCTUnwrap(root["messages"] as? [[String: Any]])
        let content = try XCTUnwrap(messages.last?["content"] as? [[String: Any]])
        XCTAssertEqual(content.first?["text"] as? String, "请查看并分析这张图片。")
        XCTAssertEqual(content.last?["type"] as? String, "image_url")
    }

    func test_onlyLatestUserTurnIncludesBase64Image() throws {
        let attachment = Attachment(type: .image, fileName: "x.jpg", mimeType: "image/jpeg", base64: "AQID")
        let old = Message(role: .user, content: "旧图", status: .completed, attachments: [attachment])
        let answer = Message(role: .assistant, content: "看到了", status: .completed)
        let current = Message(role: .user, content: "新图备注", status: .completed, attachments: [attachment])
        let data = try RequestBuilder.makeBody(config: AppConfig(), history: [old, answer, current])
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertEqual(json.components(separatedBy: "base64,AQID").count - 1, 1)
        XCTAssertTrue(json.contains("旧图"))
        XCTAssertTrue(json.contains("新图备注"))
    }

    func test_zeroMaxOutputTokensIsOmitted() throws {
        let data = try RequestBuilder.makeBody(config: AppConfig(maxOutputTokens: 0), history: [])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(json["max_tokens"])
    }

    func test_nonStreamRequestBodySetsStreamFalse() throws {
        let data = try RequestBuilder.makeBody(config: AppConfig(enableStream: false), history: [], stream: false)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["stream"] as? Bool, false)
    }

    func test_buildSystemPromptIncludesModeMemoryAndWebRules() {
        let config = AppConfig(
            mode: "coder",
            customSystemPrompt: "不要省略错误处理",
            autoWebSearch: true,
            maxToolRounds: 7,
            userProfile: "iOS 开发者",
            longTermMemory: "偏好 SwiftUI",
            notes: "项目最低 iOS 18"
        )
        let prompt = RequestBuilder.buildSystemPrompt(config: config)

        XCTAssertTrue(prompt.contains("编程助手"))
        XCTAssertTrue(prompt.contains("不要编造来源"))
        XCTAssertTrue(prompt.contains("用户自定义规则：\n不要省略错误处理"))
        XCTAssertTrue(prompt.contains("用户画像"))
        XCTAssertTrue(prompt.contains("长期记忆"))
        XCTAssertTrue(prompt.contains("用户笔记"))
        XCTAssertTrue(prompt.contains("最多进行 7 轮工具调用"))
    }
}
