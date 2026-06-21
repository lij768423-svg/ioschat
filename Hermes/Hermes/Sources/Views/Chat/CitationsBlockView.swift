import SwiftUI

struct CitationsBlockView: View {
    let citations: [Citation]
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(citations, id: \.self) { citation in
                    Button { open(citation.url) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("[\(citation.index)] \(citation.title.isEmpty ? citation.url : citation.title)")
                                .font(.caption.weight(.semibold)).multilineTextAlignment(.leading)
                            if let snippet = citation.snippet, !snippet.isEmpty {
                                Text(snippet).font(.caption2).foregroundStyle(.secondary).lineLimit(3)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain)
                }
            }.padding(.top, 6)
        } label: {
            Label("来源（\(citations.count)）", systemImage: "link")
                .font(.caption.weight(.medium))
        }
    }

    private func open(_ value: String) {
        guard let url = URL(string: value) else { return }
        UIApplication.shared.open(url)
    }
}
