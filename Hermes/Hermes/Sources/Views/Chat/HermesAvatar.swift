import SwiftUI

/// Circular assistant avatar, ported 1:1 from the HarmonyOS `HermesAvatar` component.
/// Uses the migrated `avatar.png` (black/white anime portrait) with a thin adaptive halo.
struct HermesAvatar: View {
    var size: CGFloat = 22
    var showHalo: Bool = false

    var body: some View {
        Image("HermesAvatar")
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(Color.primary.opacity(0.18), lineWidth: 1)
            }
            .shadow(color: showHalo ? Color.primary.opacity(0.12) : .clear,
                    radius: showHalo ? 6 : 0)
            .accessibilityHidden(true)
    }
}
