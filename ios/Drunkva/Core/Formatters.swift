import Foundation

enum Fmt {
    /// "2.4" rather than "2.43" - unit counts read better short.
    static func units(_ value: Double) -> String {
        value == value.rounded() ? String(format: "%.0f", value) : String(format: "%.1f", value)
    }

    static func money(_ value: Double) -> String {
        value >= 100 ? String(format: "%.0f", value) : String(format: "%.2f", value)
    }

    static func bac(_ value: Double) -> String {
        String(format: "%.3f", value)
    }

    static func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        let hours = total / 60
        let mins = total % 60
        // A session logged all at once is genuinely near-zero; "0m" reads as a bug.
        if total < 1 { return minutes > 0 ? "<1m" : "0m" }
        if hours == 0 { return "\(mins)m" }
        return "\(hours)h \(mins)m"
    }

    static func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    /// "Thursday evening", the way an activity feed labels a session.
    static func dayPart(_ date: Date) -> String {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let part: String
        switch hour {
        case 0..<5: return "Small hours"
        case 5..<12: part = "Morning"
        case 12..<17: part = "Afternoon"
        case 17..<21: part = "Evening"
        default: part = "Night"
        }
        let weekday = DateFormatter()
        weekday.dateFormat = "EEEE"
        return "\(weekday.string(from: date)) \(part.lowercased())"
    }

    static func relative(_ date: Date) -> String {
        let seconds = Date().timeIntervalSince(date)
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m ago" }
        if seconds < 86_400 { return "\(Int(seconds / 3600))h ago" }
        let days = Int(seconds / 86_400)
        if days < 7 { return "\(days)d ago" }
        if days < 30 { return "\(days / 7)w ago" }
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    static func weekLabel(_ isoDay: String) -> String {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: isoDay) else { return isoDay }
        let out = DateFormatter()
        out.dateFormat = "d/M"
        return out.string(from: date)
    }

    /// Local time with a UTC offset, e.g. "2026-08-30T23:15:00+01:00".
    ///
    /// The server reads the hour straight off this string to judge how late a
    /// session ran, so it has to be local: stamping UTC made an 11pm London pint
    /// look like a 10pm one, and in the other direction turned mornings into
    /// all-nighters.
    static func localISO(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone.current
        return formatter.string(from: date)
    }

    /// Decoder-friendly ISO parsing. The backend emits offsets as "+00:00" and
    /// occasionally without fractional seconds, so try both shapes.
    static func parseISO(_ raw: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: raw) { return date }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: raw) { return date }

        // Naive timestamps with no zone at all: assume UTC.
        let fallback = DateFormatter()
        fallback.locale = Locale(identifier: "en_US_POSIX")
        fallback.timeZone = TimeZone(secondsFromGMT: 0)
        fallback.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return fallback.date(from: raw)
    }
}
