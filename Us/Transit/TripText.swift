import Foundation

/// Every trip sentence, ported from the bot's render.py so the app says exactly what the bot said.
enum TripText {
    static let zone = "Europe/Berlin"
    static func hm(_ d: Date?) -> String { d.map { Overlap.hhmm($0, zone) } ?? "?" }

    static func label(_ leg: Transit.Leg) -> String {
        if leg.longDistance { return "Long-distance train" }
        switch leg.group {
        case .bus: return "Bus"
        case .tram: return "Tram"
        case .u: return "U-Bahn"
        case .s: return "S-Bahn"
        case .re: return "Regional train"
        case nil: return leg.walk ? "Walk" : "Service"
        }
    }

    static func emoji(_ leg: Transit.Leg) -> String {
        if leg.walk { return "🚶" }
        if leg.longDistance { return "🚄" }
        switch leg.group { case .bus: return "🚌"; case .tram: return "🚋"; case .u: return "🚇"; default: return "🚆" }
    }

    static func vehicle(_ leg: Transit.Leg) -> String {
        switch leg.group { case .bus: return "bus"; case .tram: return "tram"; default: return "train" }
    }

    static func rail(_ leg: Transit.Leg) -> Bool { leg.group == .u || leg.group == .s || leg.group == .re }

    static func name(_ s: Transit.Stop) -> String { ["END", "START", ""].contains(s.name) ? "your destination" : s.name }

    /// ", platform 2" / ", stand B", plus a warning when it moved.
    static func platform(_ leg: Transit.Leg, _ s: Transit.Stop) -> String {
        guard let track = s.track else { return "" }
        let t = track.replacingOccurrences(of: #"^(Gl\.?|Gleis)\s*"#, with: "", options: .regularExpression)
        let moved = s.scheduledTrack.map { $0 != track ? " ⚠️ changed from \($0)" : "" } ?? ""
        return ", \(rail(leg) ? "platform" : "stand") \(t)\(moved)"
    }

    static func delay(_ leg: Transit.Leg) -> String {
        if leg.isCancelled { return " ❌ cancelled" }
        if !leg.isLive { return " (no live data)" }
        return leg.delayMin > 0 ? " (+\(leg.delayMin) min)" : " (on time)"
    }

    static func night(_ leg: Transit.Leg) -> Bool {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: zone)!
        let h = cal.component(.hour, from: leg.startTime)
        return leg.line.range(of: #"^N\d"#, options: .regularExpression) != nil || h >= 22 || h < 5
    }

    static func changes(_ j: Transit.Journey) -> String {
        j.changes == 0 ? "direct" : "\(j.changes) change\(j.changes > 1 ? "s" : "")"
    }

    static func warn(_ j: Transit.Journey) -> Bool { j.rides.contains { $0.isCancelled || $0.delayMin > 3 } }

    static func ticketLine(_ j: Transit.Journey, ticket: String) -> String {
        let bad = j.rides.filter(\.longDistance).map(\.line)
        guard ticket == "Deutschlandticket" || ticket == "Semester ticket" else { return "🎟 Ticket needed" }
        if !bad.isEmpty { return "⚠️ Not covered by Deutschlandticket: \(bad.joined(separator: ", "))" }
        return "✅ Covered by Deutschlandticket" + (ticket == "Semester ticket" ? " (if your semester ticket includes it)" : "")
    }
    static let ticketNote = "Ticket info is guidance only, not fare advice."

    // MARK: Plan steps (legs_text)

    static func walk(_ leg: Transit.Leg, prev: Transit.Leg?, next: Transit.Leg?) -> String {
        let mins = max(1, Int((leg.seconds / 60).rounded())), m = Int((leg.distance ?? 0).rounded())
        if let prev, let next, !prev.walk, !next.walk {
            return "🔁 Change at \(prev.to.name): walk \(mins) min to \(next.from.name)\(platform(next, next.from)), next departure \(hm(next.startTime))\(delay(next))"
        }
        guard let next else { return "🚶 Walk \(mins) min (\(m) m) to \(name(leg.to))" }
        return "🚶 Walk \(mins) min (\(m) m) to \(name(leg.to))" + (next.walk ? "" : platform(next, next.from))
    }

    static func ride(_ leg: Transit.Leg) -> [String] {
        let dir = leg.headsign ?? "?"
        var out = ["\(emoji(leg)) \(label(leg)) \(leg.line) towards \(dir)\(night(leg) ? " 🌙" : "")",
                   "Board at \(leg.from.name)\(platform(leg, leg.from)) (the stop for \(vehicle(leg) == "bus" ? "buses" : vehicle(leg) + "s") towards \(dir))"]
        if let sign = leg.from.description { out.append("Stop sign: \(sign)") }
        out.append("Departs \(hm(leg.startTime))\(delay(leg))")
        let n = leg.stops.count - 1
        out.append("Ride \(n) stop\(n == 1 ? "" : "s"), get off at \(leg.to.name)\(platform(leg, leg.to)), arrives \(hm(leg.endTime))")
        out += (leg.alerts ?? []).prefix(2).compactMap { a in
            let t = [a.headerText, a.descriptionText].compactMap { $0 }.joined(separator: " ")
            return t.isEmpty ? nil : translate(t)
        }
        return out
    }

    /// One step per leg in legs[a..<b]: walking, changes and rides.
    static func steps(_ j: Transit.Journey, from a: Int = 0, to b: Int? = nil) -> [Step] {
        let legs = j.legs
        var out: [Step] = []
        for i in a..<(b ?? legs.count) {
            let leg = legs[i], prev = i > 0 ? legs[i - 1] : nil, next = i + 1 < legs.count ? legs[i + 1] : nil
            if leg.walk {
                let transfer = prev.map { !$0.walk } ?? false && next.map { !$0.walk } ?? false
                if leg.seconds >= 30 || !transfer {
                    out.append(Step(kind: .walk, lines: [walk(leg, prev: prev, next: next)], legIndex: i))
                } else if let prev, let next {
                    out.append(Step(kind: .change, lines: ["🔁 Change at \(prev.to.name), next departure \(hm(next.startTime))"], legIndex: i))
                }
            } else {
                if let prev, !prev.walk {
                    out.append(Step(kind: .change, lines: ["🔁 Change at \(prev.to.name), next departure \(hm(leg.startTime))"], legIndex: i))
                }
                out.append(Step(kind: .ride, lines: ride(leg), legIndex: i))
            }
        }
        return out
    }

    struct Step: Identifiable {
        enum Kind { case walk, change, ride }
        var id: String { "\(legIndex)\(kind)" }
        let kind: Kind
        let lines: [String]
        let legIndex: Int
    }

    // MARK: Live messages

    static func boardingCheck(_ leg: Transit.Leg) -> String {
        "Right \(vehicle(leg))? \(label(leg)) \(leg.line) towards \(leg.headsign ?? "?"). Check the sign on the front."
    }
    static func tracking(_ leg: Transit.Leg, threshold: Int) -> String {
        "✅ Tracking your ride. You’ll get an alert \(threshold) stops before \(leg.to.name) and again when it’s time to get off."
    }
    static func hint(_ leg: Transit.Leg) -> String {
        switch leg.group {
        case .bus, .tram: return "🔔 Press the stop button now."
        case nil: return ""
        default: return "🚪 Press the door button if the doors don't open."
        }
    }
    static func alert(_ key: RideTracker.Alert, _ leg: Transit.Leg, stopsLeft: Int, eta: Int?) -> String {
        let soon = eta.map { " (about \($0) min)" } ?? ""
        switch key {
        case .nLeft: return "🔔 Your stop is in \(stopsLeft) stops: \(leg.to.name)\(soon)"
        case .next: return "⏭ Next stop is yours: \(leg.to.name)\(soon)\n\(hint(leg))"
        case .off: return "🚪 Get off now: \(leg.to.name)"
        case .wrongWay: return "↩️ This doesn't look like the right direction. Check the destination sign: it should say \(leg.headsign ?? "?")."
        case .missed: return "😬 You passed \(leg.to.name). Get off at the next stop."
        }
    }
    static func leaveIn(_ mins: Int, _ leg: Transit.Leg) -> String { "⏰ Leave in \(mins) min to catch the \(hm(leg.startTime)) \(leg.line)." }
    static func leaveNow(_ leg: Transit.Leg) -> String { "🏃 Leave now to catch the \(hm(leg.startTime)) \(leg.line)." }
    static func cantMake(_ leg: Transit.Leg) -> String { "😬 You probably can't make the \(hm(leg.startTime)) \(leg.line) any more." }
    static func lastHome(_ j: Transit.Journey) -> String {
        "🌙 Last connection tonight: \(hm(j.start)) (\(j.rides.map(\.line).joined(separator: " → "))), arrives \(hm(j.end))."
    }
    static let finished = "🎉 Trip finished."
    static let dataStale = "📡 Can't reach the live transit data right now. Still trying; times may be out of date."
    static let gpsStale = "📡 No live location (tunnel?). Using the vehicle's live times instead, so alerts may be a little less precise."

    static func wakeAlert(soon: Bool, _ place: String, eta: Int?) -> String {
        soon ? "🔔 \(place) is coming up\(eta.map { " in about \($0) min" } ?? ""). Get ready."
             : "🚪 Get off at the next stop: \(place)\nCheck the name on the display. On a bus or tram, press the stop button."
    }

    /// Compare a refreshed leg with what they was last told (watch_changes).
    static func changes(old: Transit.Leg, new: Transit.Leg) -> [String] {
        let n = "\(label(new)) \(new.line)"
        var out: [String] = []
        if new.isCancelled && !old.isCancelled { out.append("❌ \(n) at \(hm(new.scheduledStartTime ?? new.startTime)) is cancelled.") }
        if new.delayMin > 3 && abs(new.delayMin - old.delayMin) >= 2 { out.append("⏱ \(n) now leaves \(hm(new.startTime)) (+\(new.delayMin) min).") }
        if let t = new.from.track, let was = old.from.track, t != was { out.append("🔀 Platform change: \(n) now leaves from platform \(t) (was \(was)).") }
        return out
    }

    // MARK: German disruption texts -> one English line

    static let phrases: [String: String] = [
        "schienenersatzverkehr": "rail replacement bus", "ersatzverkehr": "replacement service", "pendelverkehr": "shuttle service",
        "fahrtausfall": "cancelled", "zugausfall": "train cancelled", "teilausfall": "partly cancelled", "fällt aus": "cancelled",
        "entfällt": "cancelled", "ausfall": "cancelled", "halt entfällt": "stop skipped", "ohne halt": "not stopping",
        "zusätzlicher halt": "extra stop", "verspätung": "delay", "umleitung": "diversion", "haltestelle verlegt": "stop moved",
        "verlegt": "moved", "gleiswechsel": "platform change", "gleisänderung": "platform change", "bauarbeiten": "construction work",
        "baumaßnahme": "construction work", "technische störung": "technical fault", "signalstörung": "signal fault",
        "weichenstörung": "points failure", "stellwerksstörung": "signal box fault", "störung": "disruption", "streik": "strike",
        "polizeieinsatz": "police operation", "feuerwehreinsatz": "fire brigade operation", "notarzteinsatz": "medical emergency",
        "unfall": "accident", "unwetter": "severe weather", "aufzug": "lift", "außer betrieb": "out of service",
        "eingeschränkt": "limited service", "unregelmäßig": "irregular service", "endet vorzeitig": "terminates early",
        "kurzfristig": "at short notice",
    ]

    static func translate(_ text: String) -> String {
        var covered = text.lowercased(), found: [String] = []
        for de in phrases.keys.sorted(by: { $0.count > $1.count }) where covered.contains(de) {
            if !found.contains(phrases[de]!) { found.append(phrases[de]!) }
            covered = covered.replacingOccurrences(of: de, with: " ")
        }
        guard !found.isEmpty else { return "ℹ️ Service notice (German): \(text)" }
        let line = "ℹ️ " + found.joined(separator: ", ").prefix(1).uppercased() + found.joined(separator: ", ").dropFirst()
        return covered.range(of: "[a-zäöüß]{4,}", options: .regularExpression) != nil ? "\(line)\n\(text)" : line
    }
}
