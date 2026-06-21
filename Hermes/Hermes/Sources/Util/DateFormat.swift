import Foundation

enum DateFormat {
    static let hhmmss: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static let hhmm: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private static let monthDayTime: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M/d HH:mm"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// Message timestamp, ported from HarmonyOS `formatTime`:
    /// same day → `HH:mm`, otherwise → `M/d HH:mm`.
    static func messageTime(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return hhmm.string(from: date)
        }
        return monthDayTime.string(from: date)
    }
}
