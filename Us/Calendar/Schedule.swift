import SwiftUI
import EventKit
import UserNotifications

// MARK: .ics timetable links (many universities publish one)

enum ICS {
    struct Item: Equatable { let title: String; let start: Date; let end: Date }

    /// Timed events between `from` and `to`, with weekly/daily repeats expanded. All-day and cancelled events are skipped.
    static func parse(_ text: String, from: Date, to: Date) -> [Item] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
            .reduce(into: [String]()) { out, l in
                if (l.hasPrefix(" ") || l.hasPrefix("\t")), !out.isEmpty { out[out.count - 1] += l.dropFirst() } else { out.append(l) }
            }
        var items: [Item] = [], ev: [String: (params: [String: String], value: String)]? = nil, exdates: [Date] = []
        for line in lines {
            if line == "BEGIN:VEVENT" { ev = [:]; exdates = []; continue }
            if line == "END:VEVENT", let e = ev {
                ev = nil
                guard e["STATUS"]?.value != "CANCELLED", let s = e["DTSTART"], s.params["VALUE"] != "DATE",
                      let start = date(s.value, s.params["TZID"]) else { continue }
                let end = e["DTEND"].flatMap { date($0.value, $0.params["TZID"]) }
                    ?? e["DURATION"].map { start.addingTimeInterval(duration($0.value)) } ?? start.addingTimeInterval(3600)
                let title = unescape(e["SUMMARY"]?.value ?? "Busy")
                for t in occurrences(start, rule: e["RRULE"]?.value, until: to) where t.addingTimeInterval(end.timeIntervalSince(start)) > from && t < to
                    && !exdates.contains(t) {
                    items.append(Item(title: title, start: t, end: t.addingTimeInterval(end.timeIntervalSince(start))))
                }
                continue
            }
            guard ev != nil, let colon = line.firstIndex(of: ":") else { continue }
            let head = line[..<colon].split(separator: ";").map(String.init)
            var params: [String: String] = [:]
            for p in head.dropFirst() { let kv = p.split(separator: "=", maxSplits: 1); if kv.count == 2 { params[String(kv[0])] = String(kv[1]) } }
            let value = String(line[line.index(after: colon)...])
            if head[0] == "EXDATE" { exdates += value.split(separator: ",").compactMap { date(String($0), params["TZID"]) } }
            else { ev?[head[0]] = (params, value) }
        }
        return items.sorted { $0.start < $1.start }
    }

    /// 20261109T101500 (floating = local), with Z (UTC), or with a TZID.
    static func date(_ v: String, _ tzid: String?) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd'T'HHmmss"
        f.timeZone = v.hasSuffix("Z") ? TimeZone(identifier: "UTC") : TimeZone(identifier: tzid ?? TimeZone.current.identifier) ?? TimeZone(identifier: TripText.zone)
        return f.date(from: v.replacingOccurrences(of: "Z", with: ""))
    }

    static func duration(_ v: String) -> TimeInterval {   // PT1H30M
        var total = 0.0, num = ""
        for c in v {
            if c.isNumber { num.append(c); continue }
            let n = Double(num) ?? 0; num = ""
            switch c { case "D": total += n * 86400; case "H": total += n * 3600; case "M": total += n * 60; case "S": total += n; default: break }
        }
        return total
    }

    /// FREQ=WEEKLY or DAILY with INTERVAL, COUNT or UNTIL. ponytail: BYDAY lists are not expanded; most timetables repeat one weekday per event.
    static func occurrences(_ start: Date, rule: String?, until limit: Date) -> [Date] {
        guard let rule else { return [start] }
        var r: [String: String] = [:]
        for p in rule.split(separator: ";") { let kv = p.split(separator: "="); if kv.count == 2 { r[String(kv[0])] = String(kv[1]) } }
        let step = (r["FREQ"] == "DAILY" ? 1 : r["FREQ"] == "WEEKLY" ? 7 : 0) * (Int(r["INTERVAL"] ?? "1") ?? 1)
        guard step > 0 else { return [start] }
        let until = r["UNTIL"].flatMap { date($0.count == 8 ? $0 + "T235959Z" : $0, nil) } ?? limit
        let count = Int(r["COUNT"] ?? "") ?? 500
        var out: [Date] = [], t = start
        while t <= min(until, limit) && out.count < count {
            out.append(t)
            t = Calendar(identifier: .gregorian).date(byAdding: .day, value: step, to: t)!
        }
        return out
    }

    static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\n", with: " ").replacingOccurrences(of: "\\,", with: ",").replacingOccurrences(of: "\\;", with: ";")
    }
}

// MARK: Import from the iPhone Calendar (chosen calendars) and the .ics link

enum CalendarImport {
    @MainActor static func run(_ model: AppModel) async {
        let d = UserDefaults.standard
        let from = Calendar.current.startOfDay(for: .now), to = Date.now.addingTimeInterval(14 * 86400)
        var mine: [Event] = []

        let store = EKEventStore()
        let granted: Bool
        if #available(iOS 17, *) { granted = (try? await store.requestFullAccessToEvents()) ?? false }
        else { granted = (try? await store.requestAccess(to: .event)) ?? false }
        if granted {
            let chosen = Set(d.stringArray(forKey: "calendarIDs") ?? []), titles = Set(d.stringArray(forKey: "titleCalendarIDs") ?? [])
            let cals = store.calendars(for: .event).filter { chosen.isEmpty || chosen.contains($0.calendarIdentifier) }
            if !cals.isEmpty {
                mine += store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: cals)).filter { !$0.isAllDay }.map {
                    Event(owner: model.who, title: $0.title ?? "Busy", start: $0.startDate, end: $0.endDate, imported: true,
                          showTitle: titles.contains($0.calendar.calendarIdentifier))
                }
            }
        }

        if let link = d.string(forKey: "icsURL"), !link.isEmpty,
           let url = URL(string: link.replacingOccurrences(of: "webcal://", with: "https://")),
           let (data, _) = try? await URLSession.shared.data(from: url), let text = String(data: data, encoding: .utf8) {
            mine += ICS.parse(text, from: from, to: to).map {
                Event(owner: model.who, title: $0.title, start: $0.start, end: $0.end, imported: true, showTitle: d.bool(forKey: "icsTitles"))
            }
        }
        model.events = model.events.filter { !($0.imported == true && $0.owner == model.who) } + mine
    }
}

// MARK: Automatic "In class" status

extension AppModel {
    /// While one of my events is on, my status shows it (its title only if that title is shared). A hand-set status wins.
    func autoStatus() {
        guard me.status == nil || me.status?.auto == true else { return }
        let now = Date.now
        if let e = calendarEvents.first(where: { $0.owner == who && $0.request != true && $0.allDay != true && $0.start <= now && $0.end > now }) {   // repeats count too
            let text = e.shared || (e.showTitle ?? me.shares.calendarTitles) ? e.title : "Busy"
            let s = Status(kind: .busy, text: text, until: e.end, then: "Clear", auto: true)
            if me.status != s { me.status = s }
        } else if let s = me.status, s.auto == true, s.kind == .busy, (s.until ?? .distantFuture) <= now {
            me.status = nil
        }
    }
}

// MARK: Good-morning / good-night nudges (off unless switched on)

enum Nudges {
    static func schedule() {
        let d = UserDefaults.standard, center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["nudge.morning", "nudge.night"])
        let partner = Person.me.partner.name
        for (key, id, title) in [("nudgeMorning", "nudge.morning", "Say good morning to \(partner) ☀️"),
                                 ("nudgeNight", "nudge.night", "Say goodnight to \(partner) 🌙")] where d.bool(forKey: key) {
            let m = d.object(forKey: key + "At") as? Int ?? (key == "nudgeMorning" ? 8 * 60 : 22 * 60 + 30)
            let c = UNMutableNotificationContent()
            c.title = title
            c.body = "One tap sends ❤️"
            c.categoryIdentifier = "NUDGE"
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: m / 60, minute: m % 60), repeats: true)
            center.add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
        }
    }
}

// MARK: Settings → Calendars

struct CalendarSourcesScreen: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("icsURL") private var icsURL = ""
    @AppStorage("icsTitles") private var icsTitles = false
    @State private var calendars: [EKCalendar] = []
    @State private var chosen = Set(UserDefaults.standard.stringArray(forKey: "calendarIDs") ?? [])
    @State private var titles = Set(UserDefaults.standard.stringArray(forKey: "titleCalendarIDs") ?? [])
    private let store = EKEventStore()

    var body: some View {
        let partner = model.who.partner.name
        List {
            Section {
                ForEach(calendars, id: \.calendarIdentifier) { c in
                    let id = c.calendarIdentifier
                    VStack(alignment: .leading) {
                        Toggle(isOn: Binding(get: { chosen.isEmpty || chosen.contains(id) }, set: { on in
                            if chosen.isEmpty { chosen = Set(calendars.map(\.calendarIdentifier)) }
                            if on { chosen.insert(id) } else { chosen.remove(id) }
                            save()
                        })) { HStack { Circle().fill(Color(cgColor: c.cgColor)).frame(width: 10, height: 10); Text(c.title) } }
                        Toggle("Show titles to \(partner)", isOn: Binding(get: { titles.contains(id) }, set: { on in
                            if on { titles.insert(id) } else { titles.remove(id) }
                            save()
                        }))
                        .font(.subheadline).foregroundColor(.usInk2)
                    }
                }
            } header: { Text("iPhone calendars") } footer: { Text("Titles stay private unless you switch them on; \(partner) sees “Busy”.") }

            Section {
                TextField("https://… or webcal://…", text: $icsURL).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                Toggle("Show titles to \(partner)", isOn: $icsTitles)
                Button("Import now") { Task { await CalendarImport.run(model) } }
            } header: { Text("Timetable link (.ics)") } footer: { Text("Paste your uni timetable link once. It refreshes every time you open Us.") }
        }
        .tint(.usTint)
        .navigationTitle("Calendars")
        .task {
            if #available(iOS 17, *) { _ = try? await store.requestFullAccessToEvents() } else { _ = try? await store.requestAccess(to: .event) }
            calendars = store.calendars(for: .event).sorted { $0.title < $1.title }
        }
        .onDisappear { Task { await CalendarImport.run(model) } }
    }

    private func save() {
        UserDefaults.standard.set(Array(chosen), forKey: "calendarIDs")
        UserDefaults.standard.set(Array(titles), forKey: "titleCalendarIDs")
    }
}
