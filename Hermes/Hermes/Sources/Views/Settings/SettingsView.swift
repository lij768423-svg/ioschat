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
            ScrollView {
                VStack(spacing: 20) {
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
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 40)
            }
            .background(Color(.systemBackground))
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        saveAPISettings()
                        dismiss()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                }
            }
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

    private var apiSection: some View {
        SettingsCard("API") {
            SettingTextFieldRow(
                label: "Base URL",
                placeholder: "http://localhost:11434/v1",
                text: $draftBaseURL,
                keyboardType: .URL
            )
            Divider()
            SettingTextFieldRow(
                label: "API Key",
                placeholder: "sk-…",
                text: $draftApiKey,
                isSecure: true
            )
            Divider()
            SettingTextFieldRow(
                label: "Model",
                placeholder: "llama3.2",
                text: $draftModel,
                keyboardType: .asciiCapable
            )
            Divider()
            cardButton("从服务获取模型", systemImage: "square.stack.3d.up") {
                showModelSelector = true
            }
            .disabled(draftBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Divider()
            cardButton("测试连接", systemImage: "network", trailing: isTestingConnection ? AnyView(ProgressView()) : nil) {
                Task { await testConnection() }
            }
            .disabled(isTestingConnection)

            if let connectionResult {
                Divider()
                Text(connectionResult)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
            }
            Divider()
            cardButton("保存 API 设置", systemImage: "checkmark.circle") { saveAPISettings() }
        }
    }

    private func cardButton(
        _ title: String,
        systemImage: String,
        trailing: AnyView? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.body)
                    .frame(width: 24)
                Text(title)
                Spacer()
                if let trailing { trailing }
            }
            .foregroundStyle(.primary)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var replyModeSection: some View {
        SettingsCard("回复模式") {
            Picker("模式", selection: binding(\.mode)) {
                ForEach(ReplyMode.allCases) { mode in
                    VStack(alignment: .leading) {
                        Text(mode.label)
                        Text(mode.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(mode.rawValue)
                }
            }
            .pickerStyle(.navigationLink)
            .padding(.vertical, 4)
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text("自定义系统提示词").font(.subheadline).foregroundStyle(.secondary)
                TextField("可选", text: binding(\.customSystemPrompt), axis: .vertical)
                    .lineLimit(3...8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
        }
    }

    private var generationSection: some View {
        SettingsCard("生成参数") {
            parameterSlider("Temperature", value: binding(\.temperature), range: 0...2)
            Divider()
            parameterSlider("Top P", value: binding(\.topP), range: 0...1)
            Divider()
            Stepper(value: binding(\.maxOutputTokens), in: 0...32_768, step: 256) {
                LabeledContent("最大输出", value: config.maxOutputTokens == 0 ? "由模型决定" : "\(config.maxOutputTokens) tokens")
            }
            .padding(.vertical, 8)
        }
    }

    private var conversationSection: some View {
        SettingsCard("对话与显示") {
            Toggle("流式输出", isOn: binding(\.enableStream)).padding(.vertical, 8)
            Divider()
            Toggle("渲染 Markdown", isOn: binding(\.renderMarkdown)).padding(.vertical, 8)
            Divider()
            Toggle("识别 LaTeX", isOn: binding(\.recognizeLatex)).padding(.vertical, 8)
            Divider()
            Toggle("自动联网", isOn: binding(\.autoWebSearch)).padding(.vertical, 8)
            Divider()
            Stepper(value: binding(\.maxToolRounds), in: 1...50) {
                LabeledContent("工具调用上限", value: "\(config.maxToolRounds) 轮")
            }
            .padding(.vertical, 8)
        }
    }

    private var memorySection: some View {
        SettingsCard("记忆与知识") {
            expandableField("用户画像", text: binding(\.userProfile))
            Divider()
            expandableField("长期记忆", text: binding(\.longTermMemory))
            Divider()
            expandableField("用户笔记", text: binding(\.notes))
        }
    }

    private var diagnosticsSection: some View {
        SettingsCard("诊断与超时") {
            timeoutStepper("连接超时", keyPath: \.connectTimeoutMs, range: 5...120)
            Divider()
            timeoutStepper("首包超时", keyPath: \.firstDataTimeoutMs, range: 5...300)
            Divider()
            timeoutStepper("流式空闲超时", keyPath: \.streamIdleTimeoutMs, range: 15...600)
        }
    }

    private var appearanceSection: some View {
        SettingsCard("外观") {
            HStack {
                Text("主题").font(.body)
                Spacer()
                Picker("主题", selection: themeColorBinding) {
                    ForEach(ColorMode.allCases, id: \.self) { Text(modeLabel($0)).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(.secondary)
            }
            .padding(.vertical, 6)
            Divider()
            HStack {
                Text("字号").font(.body)
                Spacer()
                Picker("字号", selection: fontScaleBinding) {
                    Text("小").tag(0.90)
                    Text("标准").tag(1.00)
                    Text("大").tag(1.12)
                    Text("特大").tag(1.24)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(.secondary)
            }
            .padding(.vertical, 6)
        }
    }

    private var dataSection: some View {
        SettingsCard("数据") {
            Button(role: .destructive) { showClearConfirm = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "trash").frame(width: 24)
                    Text("清空所有会话")
                    Spacer()
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
        }
    }

    private var aboutSection: some View {
        SettingsCard("关于") {
            LabeledContent("版本", value: "0.1.0").padding(.vertical, 8)
            Divider()
            LabeledContent("配置格式", value: "v\(PersistedAppConfig.currentSchemaVersion)").padding(.vertical, 8)
        }
    }

    private func parameterSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            LabeledContent(title, value: value.wrappedValue.formatted(.number.precision(.fractionLength(2))))
            Slider(value: value, in: range, step: 0.05)
        }
        .padding(.vertical, 8)
    }

    private func expandableField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            TextField("可选", text: text, axis: .vertical).lineLimit(2...6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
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
        }
        .padding(.vertical, 8)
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
