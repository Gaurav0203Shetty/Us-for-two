import SwiftUI
import CoreLocation
import WidgetKit
import UserNotifications

struct Event: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable { case `class`, meeting, call, flight, visit, other }
    var id = UUID()
    var owner: Person
    var title: String
    var start: Date
    var end: Date
    var kind: Kind = .other
    var shared = false               // shared events show on both calendars
    var imported: Bool?              // came from the iPhone Calendar app
    var request: Bool?               // a video call asked of the other person
    var showTitle: Bool?             // imported: this calendar's titles are shared
    var repeats: String?             // daily | weekdays | weekly | biweekly | monthly | days; nil = once
    var repeatUntil: Date?           // last day it repeats; nil = keeps going
    var repeatDays: [Int]?           // repeats == "days": weekdays it falls on, 1 = Sunday … 7 = Saturday
    var skips: [Date]?               // single repeats deleted on their own (any time that day)
    var allDay: Bool?                // start/end are midnights; drawn in the all-day strip, not the hour grid
    var zone: String? = TimeZone.current.identifier   // creator's time zone: repeats and all-day dates follow it

    static let repeatOptions = [("", "Never"), ("daily", "Every day"), ("weekdays", "Every weekday (Mon–Fri)"),
                                ("weekly", "Every week"), ("biweekly", "Every 2 weeks"), ("monthly", "Every month"),
                                ("days", "On chosen days")]

    /// This event, or each of its repeats, that overlaps `from..<to`. Repeats share the series id.
    func occurrences(from: Date, to: Date, here: TimeZone = .current) -> [Event] {
        let there = zone.flatMap(TimeZone.init(identifier:)) ?? here
        // All-day dates are calendar days, not instants: the creator's 1 Dec stays 1 Dec on the other phone.
        func local(_ e: Event) -> Event {
            guard e.allDay == true, there != here else { return e }
            var e = e; let shift = TimeInterval(there.secondsFromGMT(for: e.start) - here.secondsFromGMT(for: e.start))
            e.start += shift; e.end += shift; return e
        }
        guard let r = repeats, !r.isEmpty else { let e = local(self); return e.start < to && e.end > from ? [e] : [] }
        var cal = Calendar.current; cal.timeZone = there
        let length = end.timeIntervalSince(start)
        let step = r == "weekly" ? 7 : r == "biweekly" ? 14 : 1
        let last = min(to, repeatUntil.flatMap { cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: $0)) } ?? to)
        let skipped = skips ?? []
        func falls(_ d: Date) -> Bool {
            let wd = cal.component(.weekday, from: d)
            switch r {
            case "weekdays": return ![1, 7].contains(wd)
            case "days": return (repeatDays ?? []).contains(wd)
            default: return true
            }
        }
        var out: [Event] = []
        var i = 0, s = start
        while s < last && i < 1000 {
            if s.addingTimeInterval(length) > from && falls(s) && !skipped.contains(where: { cal.isDate($0, inSameDayAs: s) }) {
                var e = self; e.start = s; e.end = s.addingTimeInterval(length); out.append(local(e))
            }
            i += 1
            s = (r == "monthly" ? cal.date(byAdding: .month, value: i, to: start) : cal.date(byAdding: .day, value: step * i, to: start)) ?? last
        }
        return out
    }
}

extension Person: Codable {}

/// Outbound moments that also notify the other phone.
enum Outbound { case heart, tap(String), ask, home, up, snap, message, callRequest(String), callAnswer(Bool), answered, memory, thought, reacted(String), hold, checkIn(String), spot(String), quiz(String), game(String),
                       other(String, String) }   // kind, text: newer moments the Cloud Function words itself

/// Keeps "me" in the partner's view. Real transport lives in FirebaseSync.swift.
@MainActor final class Sync {
    static let shared = Sync()
    /// `-offline` (UI tests) and demo mode (code DEMO42, for App Review) run on the local demo backend.
    static var isConfigured: Bool {
        !ProcessInfo.processInfo.arguments.contains("-offline") && !UserDefaults.standard.bool(forKey: "demoMode")
            && Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    var backend: SyncBackend?

    func push(me: PersonState, pair: PairState, events: [Event]) {
        let out = me.paused ? [] : events.map { e -> Event in
            var e = e
            if !e.shared && !(e.showTitle ?? me.shares.calendarTitles) { e.title = "Busy" }   // "Busy" unless that calendar's titles are shared
            return e
        }
        backend?.push(me: filtered(me), pair: pair, events: out)
    }
    func send(_ o: Outbound) { backend?.send(o) }
    func unsend() { backend?.unsend() }
    func sendMessage(_ m: Message) { backend?.sendMessage(m) }
    func markRead(_ ids: [UUID]) { backend?.markRead(ids) }
    func react(_ id: UUID, by who: Person, _ emoji: String?) { backend?.react(id, by: who, emoji) }
    func pin(_ id: UUID, _ on: Bool) { backend?.pin(id, on) }
    func unpair() { backend?.unpair() }

    /// Only what the person chose to share leaves the phone.
    private func filtered(_ p: PersonState) -> PersonState {
        var out = p
        if p.paused { out.location = nil; out.status = nil; out.trip = nil; out.sharingUntil = nil }
        if !p.isSharing { out.location = nil }
        if !p.shares.status { out.status = nil }
        if !p.shares.trips { out.trip = nil }
        if !p.shares.gotHome { out.homeAt = nil }
        return out
    }
}

@MainActor protocol SyncBackend {
    func push(me: PersonState, pair: PairState, events: [Event])
    func send(_ o: Outbound)
    func unsend()
    func sendMessage(_ m: Message)
    func markRead(_ ids: [UUID])
    func react(_ id: UUID, by who: Person, _ emoji: String?)
    func pin(_ id: UUID, _ on: Bool)
    func unpair()
}

/// Location while sharing, and the home geofence for "got home" (automatic).
final class LocationFeed: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    static let shared = LocationFeed()
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.distanceFilter = 50
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func start() {
        manager.requestWhenInUseAuthorization()
        manager.startMonitoringSignificantLocationChanges()   // ponytail: low power; add startUpdatingLocation if the map feels stale
        manager.startUpdatingLocation()
    }

    func stop() { manager.stopUpdatingLocation(); manager.stopMonitoringSignificantLocationChanges() }

    func watchHome() {
        let d = UserDefaults.standard
        guard d.string(forKey: "gotHome") == "automatic", d.double(forKey: "homeLat") != 0 else { return }
        let home = CLCircularRegion(center: .init(latitude: d.double(forKey: "homeLat"), longitude: d.double(forKey: "homeLon")),
                                    radius: d.object(forKey: "homeRadius") as? Double ?? 100, identifier: "home")
        home.notifyOnExit = false
        manager.startMonitoring(for: home)
    }

    /// Opt-in geofences for "At <place>" status. Only places the person switched on in Settings.
    func watchPlaces() {
        struct P: Decodable { let lat: Double; let lon: Double }
        let d = UserDefaults.standard
        let saved = d.data(forKey: "savedPlaces").flatMap { try? JSONDecoder().decode([String: P].self, from: $0) } ?? [:]
        let on = Set(d.stringArray(forKey: "presencePlaces") ?? [])
        for r in manager.monitoredRegions where r.identifier.hasPrefix("place:") { manager.stopMonitoring(for: r) }
        for (name, p) in saved where on.contains(name) {
            let r = CLCircularRegion(center: .init(latitude: p.lat, longitude: p.lon), radius: 120, identifier: "place:\(name)")
            manager.startMonitoring(for: r)   // ponytail: iOS allows 20 regions; fine for a handful of places
        }
    }

    var current: CLLocation? { manager.location }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in
            let model = AppModel.shared
            guard model.me.isSharing else { if !model.me.paused { model.stopSharing() }; return }
            model.me.location = Coord(lat: c.latitude, lon: c.longitude)
        }
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in
            if id == "home" { AppModel.shared.gotHome(automatic: true) }
            if id.hasPrefix("place:") { AppModel.shared.enterPlace(String(id.dropFirst(6))) }
        }
    }

    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        let id = region.identifier
        guard id.hasPrefix("place:") else { return }
        Task { @MainActor in AppModel.shared.exitPlace(String(id.dropFirst(6))) }
    }
}

/// Local notifications and the action buttons on every notification (L3, A23, A24, G8, G9).
enum Notify {
    static func now(_ title: String, _ body: String, category: String? = nil) { at(.now.addingTimeInterval(1), title, body, category: category) }

    static func at(_ date: Date, _ title: String, _ body: String, category: String? = nil, id: String = UUID().uuidString) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        if let category { c.categoryIdentifier = category }
        let t = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: t))
    }

    /// A24: "Told PartnerB you're home", with Undo for 30 s.
    static func homeSent(to partner: Person) {
        at(.now.addingTimeInterval(1), "Told \(partner.name) you’re home 🏠", "Tapped by mistake? 30 s to undo.", category: "HOME_SENT", id: "homeSent")
        Task {
            try? await Task.sleep(nanoseconds: 31_000_000_000)
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["homeSent"])
        }
    }

    static func registerCategories(partner: Person) {
        func a(_ id: String, _ title: String, foreground: Bool = false) -> UNNotificationAction {
            UNNotificationAction(identifier: id, title: title, options: foreground ? [.foreground] : [])
        }
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: "HEART", actions: [a("HEART", "Reply ❤️"), a("FACETIME", "FaceTime", foreground: true)], intentIdentifiers: []),
            UNNotificationCategory(identifier: "TAP", actions: [a("TOO", "Missing you too"), a("HEART", "Send ❤️"), a("LATER", "Call later?")], intentIdentifiers: []),
            UNNotificationCategory(identifier: "HOME", actions: [a("HEART", "Send ❤️")], intentIdentifiers: []),
            UNNotificationCategory(identifier: "NUDGE", actions: [a("HEART", "Send ❤️")], intentIdentifiers: []),
            UNNotificationCategory(identifier: "HOME_SENT", actions: [a("UNDO_HOME", "Undo")], intentIdentifiers: []),
            UNNotificationCategory(identifier: "LEAVE", actions: [a("WALK", "Walk there", foreground: true), a("NEXT", "Take the next one", foreground: true)], intentIdentifiers: []),
        ])
    }
}

/// Media files (snaps, chat) in the app group container, so widgets can show them.
enum SnapFiles {
    static func url(_ file: String) -> URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.example.Us")
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(file)
    }
}

/// Which stop and lines the "ride home" widget shows; written by the Transit tab.
struct WidgetHome: Codable { let stopId: String; let stopName: String; let lines: [String] }

enum WidgetBridge {
    static func reload() { WidgetCenter.shared.reloadAllTimelines() }
}

/// Current temperature for the home card, from Open-Meteo (free, no key).
enum Weather {
    @MainActor static func refresh() async {
        let model = AppModel.shared
        guard let loc = LocationFeed.shared.current?.coordinate ?? homeCoord else { return }
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(loc.latitude)&longitude=\(loc.longitude)&current=temperature_2m")!
        struct R: Decodable { struct C: Decodable { let temperature_2m: Double }; let current: C }
        if let (data, _) = try? await URLSession.shared.data(from: url), let r = try? JSONDecoder().decode(R.self, from: data) {
            model.me.tempC = Int(r.current.temperature_2m.rounded())
        }
        if let place = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: loc.latitude, longitude: loc.longitude)).first {
            model.me.city = place.locality ?? model.me.city
        }
        model.me.timeZone = TimeZone.current.identifier
    }

    private static var homeCoord: CLLocationCoordinate2D? {
        let d = UserDefaults.standard
        return d.double(forKey: "homeLat") == 0 ? nil : .init(latitude: d.double(forKey: "homeLat"), longitude: d.double(forKey: "homeLon"))
    }
}
