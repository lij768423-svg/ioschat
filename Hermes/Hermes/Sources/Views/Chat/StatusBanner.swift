import SwiftUI

/// Streaming status row: three-dot marquee + phase label (aligned to HarmonyOS).
struct StatusBanner: View {
    let phase: String

    var body: some View {
        HStack(spacing: 6) {
            AnimatedDots(dotSize: 6, gap: 4, color: .secondary)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var label: String {
        let value = phase.lowercased()
        if value.contains("search") || value.contains("检索") { return "正在检索…" }
        if value.contains("tool") || value.contains("工具") { return "正在调用工具…" }
        if value.contains("image") || value.contains("图片") { return "正在生成图片…" }
        if value.contains("think") || value.contains("思考") { return "正在思考…" }
        if value.contains("compos") || value.contains("组织") { return "正在组织回答…" }
        return phase.isEmpty ? "Hermes 正在思考…" : phase
    }
}
