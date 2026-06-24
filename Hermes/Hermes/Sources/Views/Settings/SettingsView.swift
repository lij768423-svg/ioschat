import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeStore.self) private var themeStore
    @Environment(AppConfig.self) private var config

    @State private var draftBaseURL = ""
    @State private var draftApiKey = ""
    @State private var draftModel = ""
    @State private var showModelSelector = false
    @State private var showClearConfirm = false
    @State private var isTestingConnection = false
    @State private var connectionResult: String?

    private let chatService = ChatService.shared
    private let modelsAPI = ModelsAPI()

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        apiSection
                        replyModeSection
                        generationSection
                        conversationSection
                        memorySection
                        diagnosticsSection
                        appearanceSection
                        dataSection
                        aboutSection
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 20)
                    .padding(.bottom, 44)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog("清空所有会话？", isPresented: $showClearConfirm) {
                Button("清空", role: .destructive) { Task { await clearAll() } }
                Button("取消", role: .cancel) {}
            } message: {
                Text("这将删除所有消息并新建一个空白会话，无法撤销。")
            }
            .sheet(isPresented: $showModelSelector) {
                ModelSelectorSheet(
                    baseURL: draftBaseURL,
                    apiKey: normalizedKey,
                    timeoutMs: config.connectTimeoutMs,
                    selection: $draftModel
                )
            }
        }
        .task { loadDrafts() }
        .onDisappear { persistAll() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("设置")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)
                Text("连接、模型与对话偏好")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.42))
            }
            Spacer(minLength: 12)
            Button {
                saveAPISettings()
                dismiss()
            } label: {
                Text("完成")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 15)
                    .frame(height: 44)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.095))
                    )
                    .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(Color.white.opacity(0.09), lineWidth: 0.7)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("完成")
        }
        .padding(.top, 2)
        .padding(.bottom, 2)
    }

    private var apiSection: some View {
        SettingsCard("API / MODEL", footer: "API Key 只保存在 Keychain；Base URL 与 Model 保存到本地配置。") {
            VStack(alignment: .leading, spacing: 12) {
                connectionHeader
                SettingsDivider()
                SettingTextFieldRow(
                    label: "Base URL",
                    placeholder: "http://localhost:11434/v1",
                    text: $draftBaseURL,
                    keyboardType: .URL
                )
                SettingsDivider()
                SettingTextFieldRow(
                    label: "API Key",
                    placeholder: "sk-…",
                    text: $draftApiKey,
                    isSecure: true
                )
                SettingsDivider()
                SettingTextFieldRow(
                    label: "Model",
                    placeholder: "llama3.2",
                    text: $draftModel,
                    keyboardType: .asciiCapable
                )
                actionStrip
            }
        }
    }

    private var connectionHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: "network")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white.opacity(0.86))
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.white.opacity(0.08)))
                .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 0.7))

            VStack(alignment: .leading, spacing: 3) {
                Text("连接面板")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.94))
                Text(draftModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "尚未选择模型" : draftModel)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.42))
                    .lineLimit(1)
            }
            Spacer()
            connectionPill
        }
        .padding(.vertical, 3)
    }

    private var connectionPill: some View {
        HStack(spacing: 5) {
            if isTestingConnection {
                ProgressView()
                    .controlSize(.mini)
                    .tint(.white.opacity(0.75))
            } else {
                Circle()
                    .fill(connectionResult?.hasPrefix("连接成功") == true ? Color.green.opacity(0.82) : Color.white.opacity(0.32))
                    .frame(width: 6, height: 6)
            }
            Text(connectionPillText)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(0.7))
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.07)))
        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 0.6))
    }

    private var connectionPillText: String {
        if isTestingConnection { return "测试中" }
        guard let connectionResult else { return "未测试" }
        return connectionResult.hasPrefix("连接成功") ? "已连接" : "失败"
    }

    private var actionStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let connectionResult {
                Text(connectionResult)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(connectionResult.hasPrefix("连接成功") ? 0.68 : 0.56))
                    .lineLimit(2)
                    .padding(.top, 2)
            }
            HStack(spacing: 8) {
                actionPill("模型", systemImage: "square.stack.3d.up") {
                    showModelSelector = true
                }
                .disabled(draftBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("从服务获取模型")

                actionPill("测试", systemImage: "globe") {
                    Task { await testConnection() }
                }
                .disabled(isTestingConnection)
                .accessibilityLabel("测试连接")

                actionPill("保存", systemImage: "checkmark") {
                    saveAPISettings()
                }
                .accessibilityLabel("保存 API 设置")
            }
        }
        .padding(.top, 2)
    }

    private func actionPill(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.86))
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
                .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .opacity(title == "模型" && draftBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.38 : 1)
    }

    private var replyModeSection: some View {
        SettingsCard("回复模式") {
            SettingRow("模式") {
                Picker("模式", selection: binding(\.mode)) {
                    ForEach(ReplyMode.allCases) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(.white.opacity(0.68))
            }
            SettingsDivider()
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("自定义系统提示词")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.86))
                    Spacer()
                    Text(currentReplyModeSubtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.36))
                }
                TextField("可选", text: binding(\.customSystemPrompt), axis: .vertical)
                    .lineLimit(3...8)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.055)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 0.6))
            }
            .padding(.vertical, 9)
        }
    }

    private var generationSection: some View {
        SettingsCard("生成参数") {
            parameterSlider("Temperature", value: binding(\.temperature), range: 0...2)
            SettingsDivider()
            parameterSlider("Top P", value: binding(\.topP), range: 0...1)
            SettingsDivider()
            Stepper(value: binding(\.maxOutputTokens), in: 0...32_768, step: 256) {
                LabeledContent("最大输出", value: config.maxOutputTokens == 0 ? "由模型决定" : "\(config.maxOutputTokens) tokens")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.86))
            }
            .tint(.white.opacity(0.72))
            .padding(.vertical, 9)
        }
    }

    private var conversationSection: some View {
        SettingsCard("对话与显示") {
            SettingToggleRow(label: "流式输出", isOn: binding(\.enableStream))
            SettingsDivider()
            SettingToggleRow(label: "渲染 Markdown", isOn: binding(\.renderMarkdown))
            SettingsDivider()
            SettingToggleRow(label: "识别 LaTeX", isOn: binding(\.recognizeLatex))
            SettingsDivider()
            SettingToggleRow(label: "自动联网", isOn: binding(\.autoWebSearch))
            SettingsDivider()
            Stepper(value: binding(\.maxToolRounds), in: 1...50) {
                LabeledContent("工具调用上限", value: "\(config.maxToolRounds) 轮")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.86))
            }
            .tint(.white.opacity(0.72))
            .padding(.vertical, 9)
        }
    }

    private var memorySection: some View {
        SettingsCard("记忆与知识") {
            expandableField("用户画像", text: binding(\.userProfile))
            SettingsDivider()
            expandableField("长期记忆", text: binding(\.longTermMemory))
            SettingsDivider()
            expandableField("用户笔记", text: binding(\.notes))
        }
    }

    private var diagnosticsSection: some View {
        SettingsCard("诊断与超时") {
            timeoutStepper("连接超时", keyPath: \.connectTimeoutMs, range: 5...120)
            SettingsDivider()
            timeoutStepper("首包超时", keyPath: \.firstDataTimeoutMs, range: 5...300)
            SettingsDivider()
            timeoutStepper("流式空闲超时", keyPath: \.streamIdleTimeoutMs, range: 15...600)
        }
    }

    private var appearanceSection: some View {
        SettingsCard("外观") {
            SettingRow("主题") {
                Picker("主题", selection: themeColorBinding) {
                    ForEach(ColorMode.allCases, id: \.self) { Text(modeLabel($0)).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(.white.opacity(0.68))
            }
            SettingsDivider()
            SettingRow("字号") {
                Picker("字号", selection: fontScaleBinding) {
                    Text("小").tag(0.90)
                    Text("标准").tag(1.00)
                    Text("大").tag(1.12)
                    Text("特大").tag(1.24)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(.white.opacity(0.68))
            }
        }
    }

    private var dataSection: some View {
        SettingsCard("数据") {
            Button(role: .destructive) { showClearConfirm = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "trash")
                        .frame(width: 24)
                    Text("清空所有会话")
                    Spacer()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.red.opacity(0.88))
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var aboutSection: some View {
        SettingsCard("关于") {
            SettingRow("版本") {
                Text("0.1.0")
            }
            SettingsDivider()
            SettingRow("配置格式") {
                Text("v\(PersistedAppConfig.currentSchemaVersion)")
            }
        }
    }

    private func parameterSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            LabeledContent(title, value: value.wrappedValue.formatted(.number.precision(.fractionLength(2))))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.86))
            Slider(value: value, in: range, step: 0.05)
                .tint(.white.opacity(0.72))
        }
        .padding(.vertical, 9)
    }

    private func expandableField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.86))
            TextField("可选", text: text, axis: .vertical)
                .lineLimit(2...6)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.055)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 9)
    }

    private func timeoutStepper(
        _ title: String,
        keyPath: ReferenceWritableKeyPath<AppConfig, Int>,
        range: ClosedRange<Int>
    ) -> some View {
        let seconds = Binding<Int>(
            get: { config[keyPath: keyPath] / 1_000 },
            set: { config[keyPath: keyPath] = $0 * 1_000 }
        )
        return Stepper(value: seconds, in: range, step: 5) {
            LabeledContent(title, value: "\(seconds.wrappedValue) 秒")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.86))
        }
        .tint(.white.opacity(0.72))
        .padding(.vertical, 9)
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<AppConfig, Value>) -> Binding<Value> {
        Binding(get: { config[keyPath: keyPath] }, set: { config[keyPath: keyPath] = $0 })
    }

    private var themeColorBinding: Binding<ColorMode> {
        Binding(get: { themeStore.colorMode }, set: {
            themeStore.update(mode: $0)
            config.colorMode = $0
        })
    }

    private var fontScaleBinding: Binding<Double> {
        Binding(get: { config.fontScale }, set: {
            config.fontScale = $0
            themeStore.update(fontScale: $0)
        })
    }

    private var currentReplyModeSubtitle: String {
        ReplyMode(rawValue: config.mode)?.subtitle ?? "自定义"
    }

    private var normalizedKey: String? {
        let key = draftApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return key.isEmpty ? nil : key
    }

    private func loadDrafts() {
        draftBaseURL = config.baseURL
        draftModel = config.model
        draftApiKey = KeychainStore.read() ?? ""
    }

    private func saveAPISettings() {
        config.baseURL = draftBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        config.model = draftModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if let key = normalizedKey {
            _ = try? KeychainStore.save(apiKey: key)
        } else {
            _ = try? KeychainStore.delete()
        }
        persistAll()
    }

    private func persistAll() {
        let snap = PersistedAppConfig.from(config)
        Task { await PersistenceStore.shared.saveConfigNow(snap) }
    }

    @MainActor
    private func testConnection() async {
        isTestingConnection = true
        connectionResult = nil
        defer { isTestingConnection = false }
        let start = ContinuousClock.now
        do {
            try await modelsAPI.testConnection(
                baseURL: draftBaseURL,
                apiKey: normalizedKey,
                timeoutMs: config.connectTimeoutMs
            )
            let elapsed = start.duration(to: .now)
            connectionResult = "连接成功 · \(elapsed.formatted(.units(allowed: [.seconds, .milliseconds], width: .abbreviated)))"
        } catch {
            connectionResult = "连接失败：\(error.localizedDescription)"
        }
    }

    private func clearAll() async {
        await chatService.clearAll()
        await PersistenceStore.shared.saveConversations([])
    }

    private func modeLabel(_ mode: ColorMode) -> String {
        switch mode {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

private enum ReplyMode: String, CaseIterable, Identifiable {
    case companion, quick, deep, coder, tutor
    var id: String { rawValue }
    var label: String {
        switch self {
        case .companion: "日常陪伴"
        case .quick: "快速问答"
        case .deep: "深度思考"
        case .coder: "编程助手"
        case .tutor: "学习辅导"
        }
    }
    var subtitle: String {
        switch self {
        case .companion: "温暖耐心，口语化"
        case .quick: "结论先行，不啰嗦"
        case .deep: "多角度分析"
        case .coder: "代码优先，附解释"
        case .tutor: "苏格拉底式提问"
        }
    }
}
