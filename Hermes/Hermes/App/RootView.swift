import SwiftUI

/// App entry route: shows Onboarding on first launch, ChatScreen otherwise.
struct RootView: View {
    @Environment(AppConfig.self) private var config

    var body: some View {
        if config.onboarded {
            ChatScreen()
        } else {
            OnboardingView()
        }
    }
}