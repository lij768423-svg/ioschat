import SwiftUI

@main
struct HermesApp: App {
    @State private var appConfig: AppConfig
    @State private var themeStore: ThemeStore
    @Environment(\.scenePhase) private var scenePhase
    private let chatService = ChatService.shared

    init() {
        let initialConfig = AppConfig()
        _appConfig = State(initialValue: initialConfig)
        _themeStore = State(initialValue: ThemeStore(colorMode: initialConfig.colorMode))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appConfig)
                .environment(themeStore)
                .preferredColorScheme(themeStore.preferredColorScheme)
                .tint(HermesTheme.system.palette.accent)
                .dynamicTypeSize(dynamicTypeSize(for: themeStore.fontScale))
                .task {
                    await bootstrap()
                    await NotificationService.shared.requestAuthorization()
                }
                .onChange(of: scenePhase) { _, phase in
                    // Persist immediately when leaving the foreground — a trailing-edge
                    // debounce would otherwise never fire if the process is suspended/killed.
                    if phase == .background || phase == .inactive {
                        NotificationService.shared.updateAppActive(false)
                        Task { await chatService.flushNow() }
                        Task { await DraftStore.shared.flushNow() }
                    } else if phase == .active {
                        NotificationService.shared.updateAppActive(true)
                    }
                }
        }
    }

    @MainActor
    private func bootstrap() async {
        let snap = await PersistenceStore.shared.loadConfig()
        let live = snap.revive()
        appConfig.baseURL = live.baseURL
        appConfig.model = live.model
        appConfig.colorMode = live.colorMode
        appConfig.onboarded = live.onboarded
        appConfig.mode = live.mode
        appConfig.customSystemPrompt = live.customSystemPrompt
        appConfig.temperature = live.temperature
        appConfig.topP = live.topP
        appConfig.maxOutputTokens = live.maxOutputTokens
        appConfig.enableStream = live.enableStream
        appConfig.renderMarkdown = live.renderMarkdown
        appConfig.recognizeLatex = live.recognizeLatex
        appConfig.autoWebSearch = live.autoWebSearch
        appConfig.maxToolRounds = live.maxToolRounds
        appConfig.userProfile = live.userProfile
        appConfig.longTermMemory = live.longTermMemory
        appConfig.notes = live.notes
        appConfig.connectTimeoutMs = live.connectTimeoutMs
        appConfig.firstDataTimeoutMs = live.firstDataTimeoutMs
        appConfig.streamIdleTimeoutMs = live.streamIdleTimeoutMs
        appConfig.fontScale = live.fontScale
        themeStore.update(mode: live.colorMode)
        themeStore.update(fontScale: live.fontScale)
        await chatService.bootstrap()
    }

    private func dynamicTypeSize(for scale: Double) -> DynamicTypeSize {
        switch scale {
        case ..<0.96: .small
        case ..<1.06: .medium
        case ..<1.18: .large
        default: .xLarge
        }
    }
}
