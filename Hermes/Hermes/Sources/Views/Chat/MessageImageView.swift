import SwiftUI
import UIKit
import Photos

struct MessageImageView: View {
    let source: String
    let alt: String?
    @State private var image: UIImage?
    @State private var errorMessage: String?
    @State private var showPreview = false
    @State private var saveMessage: String?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: 280, maxHeight: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .onTapGesture { showPreview = true }
            } else if errorMessage != nil {
                Button { Task { await load() } } label: { Label("图片加载失败，点击重试", systemImage: "arrow.clockwise") }.font(.caption)
            } else { ProgressView().frame(width: 120, height: 100) }
        }
        .accessibilityLabel(alt ?? "图片")
        .task(id: source) { await load() }
        .fullScreenCover(isPresented: $showPreview) {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image { Image(uiImage: image).resizable().scaledToFit().padding() }
            }
            .overlay(alignment: .top) {
                HStack {
                    Button("关闭") { showPreview = false }
                    Spacer()
                    Button { Task { await saveToPhotos() } } label: { Label("保存", systemImage: "square.and.arrow.down") }
                }.padding().foregroundStyle(.white)
            }
        }
        .alert("图片", isPresented: Binding(get: { saveMessage != nil }, set: { if !$0 { saveMessage = nil } })) {
            Button("好") { saveMessage = nil }
        } message: { Text(saveMessage ?? "") }
    }

    @MainActor private func load() async {
        image = nil; errorMessage = nil
        do {
            let data: Data
            if source.hasPrefix("data:"), let comma = source.firstIndex(of: ",") {
                guard let decoded = Data(base64Encoded: String(source[source.index(after: comma)...])) else { throw ImageError.invalid }
                data = decoded
            } else if let url = URL(string: source), url.isFileURL {
                data = try Data(contentsOf: url)
            } else if let url = URL(string: source) {
                let (remote, response) = try await URLSession.shared.data(from: url)
                guard remote.count <= 20 * 1024 * 1024,
                      (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true else { throw ImageError.invalid }
                data = remote
            } else { throw ImageError.invalid }
            guard let decoded = UIImage(data: data) else { throw ImageError.invalid }
            image = decoded
        } catch { errorMessage = error.localizedDescription }
    }

    @MainActor private func saveToPhotos() async {
        guard let image else { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { saveMessage = "没有照片写入权限。"; return }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: image) }
            saveMessage = "已保存到照片。"
        } catch { saveMessage = "保存失败：\(error.localizedDescription)" }
    }

    private enum ImageError: LocalizedError { case invalid; var errorDescription: String? { "无法读取图片" } }
}
