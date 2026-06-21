import SwiftUI

/// Three-dot marquee, ported 1:1 from the HarmonyOS `AnimatedDots` component.
/// One dot is "active" at a time, cycling every 260ms; the active dot is larger
/// and nudged up, others dim and shrink — a 220ms ease-in-out transition between.
struct AnimatedDots: View {
    var dotSize: CGFloat = 7
    var gap: CGFloat = 4
    var color: Color = .secondary

    @State private var active = 0
    private let timer = Timer.publish(every: 0.26, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(color)
                    .frame(width: dotSize, height: dotSize)
                    .opacity(active == i ? 1 : 0.28)
                    .scaleEffect(active == i ? 1.12 : 0.88)
                    .offset(y: active == i ? -2 : 0)
            }
        }
        .onReceive(timer) { _ in
            withAnimation(.easeInOut(duration: 0.22)) {
                active = (active + 1) % 3
            }
        }
    }
}
