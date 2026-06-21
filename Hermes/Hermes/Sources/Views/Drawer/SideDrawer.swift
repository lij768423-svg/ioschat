import SwiftUI

/// A left side-drawer overlay. Mirrors Hermes's `components/SidePanel.ets`:
/// dimmed backdrop (tap to close), a sliding panel, and a left-edge drag-to-close gesture.
struct SideDrawer<DrawerContent: View, MainContent: View>: View {
    @Binding var isOpen: Bool
    @ViewBuilder var drawer: () -> DrawerContent
    @ViewBuilder var content: () -> MainContent

    @State private var dragOffset: CGFloat = 0   // while open: leftward drag to close (<= 0)
    @State private var openOffset: CGFloat = 0   // while closed: edge drag to open (0...width)

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            // Panel's x position: closed sits at -width, open at 0; both drags interpolate.
            let panelX = isOpen ? dragOffset : (-width + openOffset)
            let progress = isOpen ? 1 - min(1, -dragOffset / width) : min(1, openOffset / width)
            ZStack(alignment: .leading) {
                content()
                    // Left-edge interactive "swipe to open", mirroring the system back gesture.
                    .overlay(alignment: .leading) {
                        if !isOpen {
                            Color.clear
                                .frame(width: 24)
                                .frame(maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture()
                                        .onChanged { value in
                                            if value.translation.width > 0 {
                                                openOffset = min(value.translation.width, width)
                                            }
                                        }
                                        .onEnded { value in
                                            if value.translation.width > width * 0.22 || value.predictedEndTranslation.width > width * 0.5 {
                                                open()
                                            } else {
                                                withAnimation(.easeOut(duration: 0.2)) { openOffset = 0 }
                                            }
                                        }
                                )
                        }
                    }

                if progress > 0 {
                    Color.black.opacity(0.28 * progress)
                        .ignoresSafeArea()
                        .onTapGesture { close() }
                }

                drawer()
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    .background(Color(.systemBackground).ignoresSafeArea())
                    .overlay(alignment: .leading) {
                        // While open, a left-edge rightward swipe also closes — matching
                        // the system "back" muscle memory (edge swipe right = go back).
                        if isOpen {
                            Color.clear
                                .frame(width: 24)
                                .frame(maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture()
                                        .onEnded { value in
                                            if value.translation.width > width * 0.18 || value.predictedEndTranslation.width > width * 0.4 {
                                                close()
                                            }
                                        }
                                )
                        }
                    }
                    .offset(x: panelX)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                // Only track leftward drags to close.
                                if value.translation.width < 0 {
                                    dragOffset = value.translation.width
                                }
                            }
                            .onEnded { value in
                                if value.translation.width < -width * 0.25 {
                                    close()
                                } else {
                                    withAnimation(.easeOut(duration: 0.2)) { dragOffset = 0 }
                                }
                            }
                    )
            }
            .animation(.easeInOut(duration: 0.25), value: isOpen)
        }
    }

    private func open() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isOpen = true
            openOffset = 0
            dragOffset = 0
        }
    }

    private func close() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isOpen = false
            dragOffset = 0
            openOffset = 0
        }
    }
}
