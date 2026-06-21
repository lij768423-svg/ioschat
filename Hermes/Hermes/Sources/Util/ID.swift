import Foundation

/// Renamed from `ID` to avoid collision with `Identifiable.ID` (`String`) on
/// `Message` / `Conversation` — the latter shadows this enum in their init scopes.
enum HermesID {
    /// "c_<timestamp>_<random>" — readable, collision-resistant for MVP scale.
    static func newConversationId() -> String {
        "c_\(Int(Date().timeIntervalSince1970 * 1000))_\(randomShort())"
    }

    static func newMessageId() -> String {
        "m_\(Int(Date().timeIntervalSince1970 * 1000))_\(randomShort())"
    }

    private static func randomShort() -> String {
        String(UUID().uuidString.prefix(8)).replacingOccurrences(of: "-", with: "")
    }
}
