import XCTest
@testable import Hermes

final class DateGroupTests: XCTestCase {

    private func conv(updatedAt: Date, pinned: Bool = false) -> Conversation {
        Conversation(model: "m", updatedAt: updatedAt, pinned: pinned)
    }

    private var now: Date {
        // Fixed reference instant: 2026-06-20 12:00 local.
        var c = DateComponents()
        c.year = 2026; c.month = 6; c.day = 20; c.hour = 12
        return Calendar.current.date(from: c)!
    }

    func test_group_today() {
        let d = Calendar.current.startOfDay(for: now).addingTimeInterval(3600)
        XCTAssertEqual(ConversationGrouping.group(updatedAt: d, now: now), .today)
    }

    func test_group_yesterday() {
        let d = Calendar.current.startOfDay(for: now).addingTimeInterval(-3600)
        XCTAssertEqual(ConversationGrouping.group(updatedAt: d, now: now), .yesterday)
    }

    func test_group_last7_and_last30_and_earlier() {
        let day = 86_400.0
        let start = Calendar.current.startOfDay(for: now)
        XCTAssertEqual(ConversationGrouping.group(updatedAt: start.addingTimeInterval(-3 * day), now: now), .last7)
        XCTAssertEqual(ConversationGrouping.group(updatedAt: start.addingTimeInterval(-15 * day), now: now), .last30)
        XCTAssertEqual(ConversationGrouping.group(updatedAt: start.addingTimeInterval(-60 * day), now: now), .earlier)
    }

    func test_buildGroups_pinnedBucketFirst() {
        let day = 86_400.0
        let pinned = conv(updatedAt: now.addingTimeInterval(-40 * day), pinned: true)  // old but pinned
        let todayConv = conv(updatedAt: now)
        let groups = ConversationGrouping.buildGroups([todayConv, pinned], now: now)
        XCTAssertEqual(groups.first?.id, "pinned")
        XCTAssertEqual(groups.first?.conversations.first?.id, pinned.id)
        // Pinned conversation is excluded from its date bucket.
        XCTAssertFalse(groups.dropFirst().contains { $0.conversations.contains { $0.id == pinned.id } })
    }

    func test_buildGroups_sortsWithinBucketByUpdatedDesc() {
        let older = conv(updatedAt: now.addingTimeInterval(-3600))
        let newer = conv(updatedAt: now)
        let groups = ConversationGrouping.buildGroups([older, newer], now: now)
        let today = groups.first { $0.id == "today" }
        XCTAssertEqual(today?.conversations.map(\.id), [newer.id, older.id])
    }
}
