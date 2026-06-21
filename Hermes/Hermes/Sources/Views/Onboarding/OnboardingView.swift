import SwiftUI

/// 5-step onboarding. Mirrors Hermes OnboardingPage.ets structure:
/// 1. Welcome + choose provider preset (Ollama / OpenAI / DeepSeek / Custom)
/// 2. Base URL
/// 3. API Key
/// 4. Model
/// 5. Done
struct OnboardingView: View {
    @Environment(AppConfig.self) private var config

    @State private var step: Int = 0
    @State private var draftBaseURL: String = ""
    @State private var draftApiKey: String = ""
    @State private var draftModel: String = ""
    @State private var selectedPreset: ProviderPreset = .ollama
    @State private var showModelSelector = false

    private let totalSteps = 5

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            VStack(spacing: 0) {
                progressBar
                Spacer()
                Group {
                    switch step {
                    case 0: stepWelcome
                    case 1: stepBaseURL
                    case 2: stepApiKey
                    case 3: stepModel
                    case 4: stepFinish
                    default: stepWelcome
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .trailing)))
                .id(step)  // force animation re-trigger per step
                .animation(.easeInOut(duration: 0.25), value: step)
                Spacer()
                bottomBar
            }
            .padding()
        }
        .onAppear { resetDrafts() }
        .sheet(isPresented: $showModelSelector) {
            ModelSelectorSheet(
                baseURL: draftBaseURL,
                apiKey: draftApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draftApiKey,
                timeoutMs: config.connectTimeoutMs,
                selection: $draftModel
            )
        }
    }

    // MARK: - Step views

    private var stepWelcome: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("欢迎使用 Hermes")
                .font(.largeTitle.weight(.semibold))
            Text("选择一个接入方开始。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            VStack(spacing: 8) {
                ForEach(ProviderPreset.allCases) { preset in
                    Button {
                        selectedPreset = preset
                        applyPreset(preset)
                    } label: {
                        HStack {
                            Image(systemName: preset.icon)
                                .frame(width: 24)
                            Text(preset.label)
                            Spacer()
                            if selectedPreset == preset {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.tint)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(selectedPreset == preset
                                      ? Color.accentColor.opacity(0.15)
                                      : Color(.secondarySystemBackground))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 16)
        }
    }

    private var stepBaseURL: some View {
        VStack(spacing: 16) {
            Image(systemName: "network")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("设置 Base URL")
                .font(.title2.weight(.semibold))
            Text("你的 API 端点地址,以 /v1 结尾。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            TextField("http://localhost:11434/v1", text: $draftBaseURL)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.URL)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(.top, 8)
        }
    }

    private var stepApiKey: some View {
        VStack(spacing: 16) {
            Image(systemName: "key.fill")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("设置 API Key")
                .font(.title2.weight(.semibold))
            Text("Ollama 用户填 \"ollama\" 或留空。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            SecureField("sk-…", text: $draftApiKey)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Text("Key 仅保存在本机的 Keychain,不会上传。")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
    }

    private var stepModel: some View {
        VStack(spacing: 16) {
            Image(systemName: "cpu")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("选择模型")
                .font(.title2.weight(.semibold))
            Text("也可以稍后在设置里改。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("llama3.2", text: $draftModel)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Button {
                showModelSelector = true
            } label: {
                Label("从服务获取模型", systemImage: "square.stack.3d.up")
            }
            .buttonStyle(.bordered)
            VStack(alignment: .leading, spacing: 4) {
                Text("常见模型:").font(.caption).foregroundStyle(.secondary)
                Text("• Ollama: llama3.2, qwen2.5, gemma2")
                Text("• OpenAI: gpt-4o-mini, gpt-4o")
                Text("• DeepSeek: deepseek-chat")
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var stepFinish: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)
            Text("准备好了")
                .font(.largeTitle.weight(.semibold))
            Text("随时点右上角菜单进入设置。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Bars

    private var progressBar: some View {
        HStack(spacing: 4) {
            ForEach(0..<totalSteps, id: \.self) { i in
                Capsule()
                    .fill(i <= step ? Color.accentColor : Color(.systemGray4))
                    .frame(height: 4)
            }
        }
        .padding(.top, 8)
    }

    private var bottomBar: some View {
        HStack {
            if step > 0 && step < totalSteps - 1 {
                Button("上一步") { withAnimation { step -= 1 } }
                    .buttonStyle(.bordered)
            } else {
                Color.clear.frame(width: 1)
            }
            Spacer()
            Button(step == totalSteps - 1 ? "开始" : "下一步") {
                advance()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canAdvance)
        }
        .padding(.top, 16)
    }

    private var canAdvance: Bool {
        switch step {
        case 0: return true  // always can pick
        case 1: return !draftBaseURL.trimmingCharacters(in: .whitespaces).isEmpty
        case 2: return true   // API key optional (Ollama)
        case 3: return !draftModel.trimmingCharacters(in: .whitespaces).isEmpty
        case 4: return true
        default: return true
        }
    }

    // MARK: - Actions

    private func advance() {
        if step < totalSteps - 1 {
            withAnimation { step += 1 }
        } else {
            finish()
        }
    }

    private func finish() {
        config.baseURL = draftBaseURL
        config.model = draftModel
        config.colorMode = themeColorFromPreset
        config.onboarded = true
        let key = draftApiKey.trimmingCharacters(in: .whitespaces)
        if !key.isEmpty {
            _ = try? KeychainStore.save(apiKey: key)
        }
        Task {
            let snap = PersistedAppConfig.from(config)
            await PersistenceStore.shared.saveConfig(snap)
        }
    }

    private func resetDrafts() {
        draftBaseURL = config.baseURL.isEmpty
            ? ProviderPreset.ollama.defaultBaseURL
            : config.baseURL
        draftModel = config.model.isEmpty
            ? ProviderPreset.ollama.defaultModel
            : config.model
        draftApiKey = KeychainStore.read() ?? ""
    }

    private func applyPreset(_ preset: ProviderPreset) {
        draftBaseURL = preset.defaultBaseURL
        if !draftModel.isEmpty && preset.modelIsFixed == false {
            // leave alone
        } else {
            draftModel = preset.defaultModel
        }
    }

    private var themeColorFromPreset: ColorMode {
        // For now, follow system. Stage 2: presets can suggest a default color.
        config.colorMode
    }
}

// MARK: - Provider presets

enum ProviderPreset: String, CaseIterable, Identifiable {
    case ollama
    case openai
    case deepseek
    case custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ollama: "Ollama (本地)"
        case .openai: "OpenAI"
        case .deepseek: "DeepSeek"
        case .custom: "自定义"
        }
    }

    var icon: String {
        switch self {
        case .ollama: "laptopcomputer"
        case .openai: "globe"
        case .deepseek: "magnifyingglass.circle"
        case .custom: "slider.horizontal.3"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .ollama: "http://localhost:11434/v1"
        case .openai: "https://api.openai.com/v1"
        case .deepseek: "https://api.deepseek.com/v1"
        case .custom: "http://localhost:11434/v1"
        }
    }

    var defaultModel: String {
        switch self {
        case .ollama: "llama3.2"
        case .openai: "gpt-4o-mini"
        case .deepseek: "deepseek-chat"
        case .custom: "llama3.2"
        }
    }

    var modelIsFixed: Bool { true }  // MVP: always overwrite model on preset pick
}
