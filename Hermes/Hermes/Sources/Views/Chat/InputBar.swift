import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Bottom input bar with multi-line text field + send/stop toggle.
struct InputBar: View {
    @Binding var text: String
    @Binding var attachments: [Attachment]
    let isStreaming: Bool
    let onSend: (String, [Attachment]) -> Void
    let onCancel: () -> Void

    @FocusState private var focused: Bool
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var attachmentError: String?
    @State private var showFileImporter = false
    @State private var showPhotoPicker = false
    @State private var isCommittingSend = false
    @State private var showCamera = false

    var body: some View {
        VStack(spacing: 6) {
            if !attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(attachments) { item in
                            ZStack(alignment: .topTrailing) {
                                if item.type == .image, let data = Data(base64Encoded: item.base64), let image = UIImage(data: data) {
                                    Image(uiImage: image).resizable().scaledToFill()
                                        .frame(width: 58, height: 58).clipShape(RoundedRectangle(cornerRadius: 10))
                                } else {
                                    HStack(spacing: 6) {
                                        Image(systemName: "doc.text")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundStyle(.secondary)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.fileName)
                                                .font(.caption2.weight(.medium))
                                                .lineLimit(1)
                                            if item.lineCount > 0 {
                                                Text("\(item.lineCount) 行")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(.tertiary)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .frame(width: 150, height: 58, alignment: .leading)
                                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                                }
                                Button { attachments.removeAll { $0.id == item.id } } label: {
                                    Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.65))
                                }
                                .offset(x: 5, y: -5)
                            }
                        }
                    }.padding(.horizontal, 4)
                }
            }
            HStack(alignment: .center, spacing: 9) {
                Menu {
                    Button { showPhotoPicker = true } label: {
                        Label("照片图库", systemImage: "photo")
                    }
                    .disabled(isStreaming || attachments.count >= 4)

                    Button { showCamera = true } label: {
                        Label("拍照", systemImage: "camera")
                    }
                    .disabled(isStreaming || attachments.count >= 4 || !UIImagePickerController.isSourceTypeAvailable(.camera))

                    Button { showFileImporter = true } label: {
                        Label("文件", systemImage: "doc")
                    }
                    .disabled(isStreaming)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                }
                .foregroundStyle(.primary)
                .hermesGlassInteractive()
                .clipShape(Circle())
                .accessibilityLabel("添加附件")

                HStack(alignment: .center, spacing: 6) {
                    TextField("说点什么…", text: $text, axis: .vertical)
                        .lineLimit(1...5)
                        .focused($focused)
                        .padding(.leading, 10)
                        .padding(.vertical, 8)
                        .frame(minHeight: 42)

                    Button(action: actionTapped) {
                        Group {
                            if isCommittingSend {
                                ProgressView()
                            } else {
                                Image(systemName: isStreaming ? "stop.fill" : "arrow.up")
                                    .font(.system(size: 16, weight: .bold))
                            }
                        }
                        .frame(width: 36, height: 36)
                        .background(sendButtonBackground, in: Circle())
                        .foregroundStyle(sendButtonForeground)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(sendDisabled)
                    .accessibilityLabel(isStreaming ? "停止生成" : "发送")
                }
                .padding(4)
                .hermesGlassBar()
                .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .onChange(of: pickerItems) { _, items in Task { await importImages(items) } }
        .photosPicker(
            isPresented: $showPhotoPicker,
            selection: $pickerItems,
            maxSelectionCount: max(0, 4 - attachments.count),
            matching: .images
        )
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.plainText, .json, .sourceCode]) { result in
            importFile(result)
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                do { try addImage(image) } catch { attachmentError = error.localizedDescription }
            }.ignoresSafeArea()
        }
        .alert("无法添加图片", isPresented: Binding(get: { attachmentError != nil }, set: { if !$0 { attachmentError = nil } })) {
            Button("好") { attachmentError = nil }
        } message: { Text(attachmentError ?? "") }
    }

    private var sendDisabled: Bool {
        // While composing, SwiftUI's `text` binding stays empty even though the IME
        // is showing marked text (e.g. a half-typed Pinyin candidate). Disabling on
        // empty `text` then makes the button dead exactly when the user wants to send.
        // So: once focused, always allow the tap — actionTapped() flushes the marked
        // text via resignFirstResponder and re-checks; a genuinely empty field just
        // dismisses the keyboard and sends nothing.
        if isCommittingSend { return true }
        if isStreaming { return false }
        if focused { return false }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachments.isEmpty
    }

    private var sendButtonBackground: Color {
        sendDisabled ? Color.secondary.opacity(0.12) : HermesTheme.system.palette.userBubble
    }

    private var sendButtonForeground: Color {
        sendDisabled ? .secondary : HermesTheme.system.palette.onUserBubble
    }

    private func actionTapped() {
        if isStreaming {
            onCancel()
            return
        }
        isCommittingSend = true
        // SwiftUI's binding deliberately excludes marked/composing text. Read the
        // UIKit input control's full visible range first so sending "你好小宝宝"
        // cannot degrade to the already-committed prefix "你好".
        let responder = activeTextResponder()
        let visibleText = responder.flatMap(visibleText(in:))
        if let input = responder as? UITextInput {
            input.unmarkText()
        }
        responder?.resignFirstResponder()
        focused = false
        // One runloop turn lets UIKit finish the resign animation. The payload itself
        // comes from the synchronous visible-text snapshot above, not the delayed binding.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let snapshot = visibleText?.isEmpty == false ? visibleText! : text
            let trimmed = snapshot.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty || !attachments.isEmpty {
                onSend(trimmed, attachments)
                text = ""
                attachments = []
                pickerItems = []
            }
            isCommittingSend = false
        }
    }

    /// Finds the actual UIKit editor used by SwiftUI's TextField.
    private func activeTextResponder() -> UIView? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        for window in windows where !window.isHidden {
            if let responder = firstResponder(in: window) { return responder }
        }
        return nil
    }

    private func firstResponder(in view: UIView) -> UIView? {
        if view.isFirstResponder { return view }
        for subview in view.subviews {
            if let responder = firstResponder(in: subview) { return responder }
        }
        return nil
    }

    /// `UITextInput.text(in:)` includes the marked candidate that SwiftUI has not
    /// committed to its Binding yet.
    private func visibleText(in responder: UIView) -> String? {
        guard let input = responder as? UITextInput,
              let range = input.textRange(
                from: input.beginningOfDocument,
                to: input.endOfDocument
              )
        else { return nil }
        return input.text(in: range)
    }

    @MainActor
    private func importImages(_ items: [PhotosPickerItem]) async {
        for item in items.prefix(4 - attachments.count) {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { continue }
                guard let image = UIImage(data: data) else { throw ImportError.invalid }
                try addImage(image)
            } catch {
                attachmentError = error.localizedDescription
            }
        }
    }

    private func addImage(_ image: UIImage) throws {
        let resized = image.resizedToFit(maxDimension: 2_048)
        guard let uploadData = resized.jpegData(compressionQuality: 0.82) else { throw ImportError.invalid }
        guard uploadData.count <= 8 * 1024 * 1024 else { throw ImportError.tooLarge }
        attachments.append(Attachment(
            type: .image,
            fileName: "image-\(attachments.count + 1).jpg",
            mimeType: "image/jpeg",
            base64: uploadData.base64EncodedString(),
            sizeBytes: uploadData.count,
            width: Int(resized.size.width),
            height: Int(resized.size.height)
        ))
    }

    private enum ImportError: LocalizedError {
        case tooLarge, invalid
        var errorDescription: String? { self == .tooLarge ? "单张图片不能超过 8 MB。" : "图片格式无法读取。" }
    }

    private func importFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard data.count <= 1 * 1024 * 1024 else { throw FileImportError.tooLarge }
            guard let text = String(data: data, encoding: .utf8) else { throw FileImportError.binary }
            attachments.append(Attachment(
                type: .file,
                uri: url.absoluteString,
                fileName: url.lastPathComponent,
                mimeType: "text/plain",
                textContent: text,
                sizeBytes: data.count,
                lineCount: text.components(separatedBy: .newlines).count
            ))
        } catch { attachmentError = error.localizedDescription }
    }

    private enum FileImportError: LocalizedError {
        case tooLarge, binary
        var errorDescription: String? { self == .tooLarge ? "文本文件不能超过 1 MB。" : "只支持 UTF-8 文本文件。" }
    }
}

private extension UIImage {
    func resizedToFit(maxDimension: CGFloat) -> UIImage {
        let largest = max(size.width, size.height)
        guard largest > maxDimension else { return self }
        let scale = maxDimension / largest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: target).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
