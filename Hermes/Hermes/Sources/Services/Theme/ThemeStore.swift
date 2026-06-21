import SwiftUI
import Observation

/// Bridges `AppConfig.colorMode` into a SwiftUI-observable preferred color scheme.
/// Owned by the app root; views read via `@Environment`.
@Observable
@MainActor
final class ThemeStore {
    var colorMode: ColorMode
    var fontScale: Double

    init(colorMode: ColorMode = .system, fontScale: Double = 1.0) {
        self.colorMode = colorMode
        self.fontScale = fontScale
    }

    var preferredColorScheme: ColorScheme? { colorMode.preferredColorScheme }

    func update(mode: ColorMode) {
        self.colorMode = mode
    }

    func update(fontScale: Double) {
        self.fontScale = fontScale
    }
}
