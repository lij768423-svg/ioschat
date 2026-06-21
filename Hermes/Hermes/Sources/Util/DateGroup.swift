import Foundation

/// Date bucket for the conversation drawer. Mirrors Hermes's `utils/DateGroup.ets`.
/// - today:     >= start of today
/// - yesterday: the calendar day before today
/// - last7:     within the last 7 calendar days (today-6 … today-1)
/// - last30:    within the last 30 calendar days
/// - earlier:   anything older
enum DateGroup: String, CaseIterable, Sendable {
    case today
    case yesterday
    case last7
    case last30
    case earlier

    /// Localized section header shown in the drawer.
    var headerTitle: String {
        switch self {
        case .today: return "今天"
        case .yesterday: return "昨天"
        case .last7: return "过去 7 天"
        case .last30: return "过去 30 天"
        case .earlier: return "更早"
        }
    }
}

/// A drawer section: a header plus the conversations under it.
struct ConversationGroup: Identifiable, Sendable {
    let id: String
    let title: String
    let conversations: [Conversation]
}

enum ConversationGrouping {
    private static let msPerDay: TimeInterval = 24 * 60 * 60

    /// Classify a conversation by its `updatedAt` relative to `now`.
    static func group(updatedAt: Date, now: Date, calendar: Calendar = .current) -> DateGroup {
        let todayStart = calendar.startOfDay(for: now)
        let yesterdayStart = todayStart.addingTimeInterval(-msPerDay)
        let last7Start = todayStart.addingTimeInterval(-6 * msPerDay)
        let last30Start = todayStart.addingTimeInterval(-29 * msPerDay)

        if updatedAt >= todayStart { return .today }
        if updatedAt >= yesterdayStart { return .yesterday }
        if updatedAt >= last7Start { return .last7 }
        if updatedAt >= last30Start { return .last30 }
        return .earlier
    }

    /// Build ordered drawer sections: pinned bucket first, then date buckets.
    /// Within every bucket conversations are sorted by `updatedAt` descending.
    static func buildGroups(
        _ conversations: [Conversation],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [ConversationGroup] {
        var groups: [ConversationGroup] = []

        let pinned = conversations.filter { $0.pinned }
            .sorted { $0.updatedAt > $1.updatedAt }
        if !pinned.isEmpty {
            groups.append(ConversationGroup(id: "pinned", title: "置顶", conversations: pinned))
        }

        let unpinned = conversations.filter { !$0.pinned }
        var buckets: [DateGroup: [Conversation]] = [:]
        for conv in unpinned {
            let bucket = group(updatedAt: conv.updatedAt, now: now, calendar: calendar)
            buckets[bucket, default: []].append(conv)
        }
        for bucket in DateGroup.allCases {
            guard let list = buckets[bucket], !list.isEmpty else { continue }
            let sorted = list.sorted { $0.updatedAt > $1.updatedAt }
            groups.append(ConversationGroup(id: bucket.rawValue, title: bucket.headerTitle, conversations: sorted))
        }
        return groups
    }
}
