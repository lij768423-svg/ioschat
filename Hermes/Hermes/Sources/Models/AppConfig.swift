import Foundation
import SwiftUI

// MARK: - Color Mode

enum ColorMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

// MARK: - AppConfig

/// User-configurable settings. Persisted to disk; API key is in Keychain, not here.
@Observable
final class AppConfig: @unchecked Sendable {
    var baseURL: String
    var model: String
    /// Stage 2 — MVP persists but UI doesn't expose.
    var mode: String
    /// Stage 2 — MVP persists but UI doesn't expose.
    var customSystemPrompt: String
    var temperature: Double
    var topP: Double
    var maxOutputTokens: Int
    var enableStream: Bool
    var renderMarkdown: Bool
    var recognizeLatex: Bool
    var autoWebSearch: Bool
    var maxToolRounds: Int
    var userProfile: String
    var longTermMemory: String
    var notes: String
    var connectTimeoutMs: Int
    var firstDataTimeoutMs: Int
    var streamIdleTimeoutMs: Int
    var fontScale: Double
    var colorMode: ColorMode
    var onboarded: Bool

    init(
        baseURL: String = "http://localhost:11434/v1",
        model: String = "llama3.2",
        mode: String = "companion",
        customSystemPrompt: String = "",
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
        colorMode: ColorMode = .system,
        onboarded: Bool = false
    ) {
        self.baseURL = baseURL
        self.model = model
        self.mode = mode
        self.customSystemPrompt = customSystemPrompt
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
        self.colorMode = colorMode
        self.onboarded = onboarded
    }
}
