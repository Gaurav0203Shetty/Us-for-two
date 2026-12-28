import Foundation

/// Next window when both are awake, not in an event and not "Busy". 15-minute steps, at least 30 min, next 24 h.
enum Overlap {
    static func next(me: PersonState, partner: PersonState, events: [Event], from now: Date = .now) -> (start: Date, end: Date)? {
        let step: TimeInterval = 15 * 60
        let first = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
        let a = SleepWindow(me), b = SleepWindow(partner)

        func busy(_ p: PersonState, _ t: Date) -> Bool {
            guard let s = p.status, s.kind == .busy else { return false }
            return (s.until ?? .distantFuture) > t
        }
        func free(_ t: Date) -> Bool {
            let end = t.addingTimeInterval(step)
            return !a.contains(t) && !b.contains(t) && !busy(me, t) && !busy(partner, t)
                && !events.contains { $0.allDay != true && $0.start < end && $0.end > t }   // all-day (birthdays, trips) doesn't block free time
        }

        var start: Date?
        for i in 0..<96 {
            let t = first.addingTimeInterval(Double(i) * step)
            if free(t) {
                if start == nil { start = t }
            } else if let s = start {
                if t.timeIntervalSince(s) >= 30 * 60 { return (s, t) }
                start = nil
            }
        }
        if let s = start { return (s, first.addingTimeInterval(96 * step)) }
        return nil
    }

    static func hhmm(_ d: Date, _ zone: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.timeZone = TimeZone(identifier: zone)
        return f.string(from: d)
    }
}
