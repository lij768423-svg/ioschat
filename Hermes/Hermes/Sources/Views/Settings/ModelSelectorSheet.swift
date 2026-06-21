import SwiftUI

struct ModelSelectorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let baseURL: String
    let apiKey: String?
    let timeoutMs: Int
    @Binding var selection: String

    @State private var models: [String] = []
    @State private var query = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    private let api = ModelsAPI()

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && models.isEmpty {
                    ProgressView("正在获取模型…")
                } else if let errorMessage, models.isEmpty {
                    ContentUnavailableView {
                        Label("无法获取模型", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("重试") { Task { await loadModels() } }
                    }
                } else {
                    List(filteredModels, id: \.self) { model in
                        Button {
                            selection = model
                            dismiss()
                        } label: {
                            HStack {
                                Text(model).foregroundStyle(.primary)
                                Spacer()
                                if model == selection {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                    .searchable(text: $query, prompt: "搜索模型")
                    .refreshable { await loadModels() }
                }
            }
            .navigationTitle("选择模型")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .task { await loadModels() }
    }

    private var filteredModels: [String] {
        guard !query.isEmpty else { return models }
        return models.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    @MainActor
    private func loadModels() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            models = try await api.listModels(
                baseURL: baseURL,
                apiKey: apiKey,
                timeoutMs: timeoutMs
            )
            if models.isEmpty { errorMessage = "服务返回了空模型列表。" }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
