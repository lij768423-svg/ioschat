import Foundation

struct Attachment: Identifiable, Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable { case image, file }
    var id: String = HermesID.newMessageId()
    var type: Kind = .image
    var uri: String = ""
    var fileName: String = ""
    var mimeType: String = "image/jpeg"
    var base64: String = ""
    var textContent: String = ""
    var sizeBytes: Int = 0
    var lineCount: Int = 0
    var width: Int = 0
    var height: Int = 0
}
