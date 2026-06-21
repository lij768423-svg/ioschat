import SwiftUI

extension View {
    /// iOS 26 Liquid Glass material for the top/bottom bars.
    /// Falls back to ultraThinMaterial on earlier OSes (Hermes deploys on iOS 26 only,
    /// but this extension keeps it safe if the deployment target ever drops).
    @ViewBuilder
    func hermesGlassBar() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular)
        } else {
            self.background(.ultraThinMaterial)
        }
    }

    @ViewBuilder
    func hermesGlassInteractive() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive())
        } else {
            self.background(.ultraThinMaterial)
        }
    }
}