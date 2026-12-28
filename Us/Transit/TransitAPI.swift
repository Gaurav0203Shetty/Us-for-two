import Foundation
import CoreLocation
import MapKit
import SwiftUI

/// Transitous (MOTIS) client, ported from provider.py. Live data for Berlin, Potsdam and Chemnitz.
enum Transit {
    static let base = "https://api.transitous.org"

    enum Mode: String, CaseIterable { case s = "S", u = "U", tram = "Tram", bus = "Bus", re = "RE" }

    static func mode(_ m: String?) -> Mode? {
        switch m {
        case "SUBURBAN": return .s
        case "SUBWAY", "METRO": return .u
        case "TRAM": return .tram
        case "BUS", "COACH": return .bus
        case "REGIONAL_RAIL", "REGIONAL_FAST_RAIL", "RAIL", "LONG_DISTANCE", "HIGHSPEED_RAIL", "NIGHT_RAIL": return .re
        default: return nil
        }
    }

    struct Place: Identifiable, Hashable, Decodable {
        var id: String { stopId ?? "\(lat),\(lon)" }
        let name: String
        let stopId: String?
        let lat: Double
        let lon: Double
        let area: String
        let modes: [Mode]

        /// What the planner accepts as fromPlace/toPlace.
        var planId: String { stopId ?? "\(lat),\(lon)" }
        var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }

        init(name: String, stopId: String?, lat: Double, lon: Double, area: String = "", modes: [Mode] = []) {
            self.name = name; self.stopId = stopId; self.lat = lat; self.lon = lon; self.area = area; self.modes = modes
        }

        init(from d: Decoder) throws {
            struct Raw: Decodable { let name: String; let id: String?; let type: String?; let lat: Double; let lon: Double
                let modes: [String]?; let areas: [Area]?; struct Area: Decodable { let name: String } }
            let r = try Raw(from: d)
            self.init(name: r.name, stopId: r.type == "STOP" ? r.id : nil, lat: r.lat, lon: r.lon,
                      area: (r.areas ?? []).dropFirst().prefix(2).map(\.name).joined(separator: ", "),
                      modes: Array(Set((r.modes ?? []).compactMap(Transit.mode))).sorted { $0.rawValue < $1.rawValue })
        }
    }

    struct Stop: Decodable, Hashable {
        let name: String
        let stopId: String?
        let lat: Double
        let lon: Double
        let arrival: Date?
        var departure: Date?
        let scheduledArrival: Date?
        let scheduledDeparture: Date?
        var track: String?
        var scheduledTrack: String? = nil
        var description: String? = nil
        var cancelled: Bool?
        let arrivalTimestampReason: String?
        var departureTimestampReason: String?

        var time: Date? { departure ?? arrival }
        var planned: Date? { scheduledDeparture ?? scheduledArrival }
        var live: Bool { ["OBSERVED", "PREDICTED", "PROPAGATED"].contains(departureTimestampReason ?? arrivalTimestampReason ?? "") }
        var delayMin: Int { guard let t = time, let p = planned else { return 0 }; return Int((t.timeIntervalSince(p) / 60).rounded()) }
        var isCancelled: Bool { cancelled ?? false }
    }

    struct Departure: Decodable, Identifiable, Hashable {
        var id: String { tripId + (place.planned?.description ?? "") }
        let mode: String
        var realTime: Bool
        let headsign: String?
        let displayName: String?
        let routeShortName: String?
        let tripId: String
        let cancelled: Bool?
        let tripCancelled: Bool?
        let tripFrom: Named?             // where the vehicle started (shown for arrivals)
        var place: Stop
        struct Named: Decodable, Hashable { let name: String }

        var line: String { displayName ?? routeShortName ?? "?" }
        var group: Mode? { Transit.mode(mode) }
        var isCancelled: Bool { (cancelled ?? false) || (tripCancelled ?? false) || place.isCancelled }
        var isLive: Bool { realTime && place.live }
    }

    struct Leg: Decodable, Hashable {
        let mode: String
        var from: Stop
        var to: Stop
        var intermediateStops: [Stop]?
        var startTime: Date
        var endTime: Date
        let scheduledStartTime: Date?
        var realTime: Bool?
        let headsign: String?
        let displayName: String?
        let routeShortName: String?
        let tripId: String?
        var cancelled: Bool?
        let legGeometry: Geometry?
        var distance: Double? = nil
        var duration: Double? = nil
        var alerts: [Alert]? = nil
        struct Geometry: Decodable, Hashable { let points: String; let precision: Int? }
        struct Alert: Decodable, Hashable { let headerText: String?; let descriptionText: String? }

        var group: Mode? { Transit.mode(mode) }
        var isCancelled: Bool { (cancelled ?? false) || from.isCancelled || to.isCancelled }
        var isLive: Bool { realTime ?? false }
        var longDistance: Bool { ["LONG_DISTANCE", "HIGHSPEED_RAIL", "NIGHT_RAIL"].contains(mode) }
        var seconds: Double { duration ?? endTime.timeIntervalSince(startTime) }

        var walk: Bool { mode == "WALK" }
        var line: String { displayName ?? routeShortName ?? "" }
        var stops: [Stop] { [from] + (intermediateStops ?? []) + [to] }
        var delayMin: Int { from.delayMin }
        var path: [CLLocationCoordinate2D] { legGeometry.map { Polyline.decode($0.points, precision: $0.precision ?? 7) } ?? [] }
        var minutes: Int { Int(endTime.timeIntervalSince(startTime) / 60) }
    }

    struct Journey: Decodable, Identifiable, Hashable {
        var id: String { legs.map { "\($0.tripId ?? $0.mode)\($0.startTime)" }.joined() }
        let legs: [Leg]
        var rides: [Leg] { legs.filter { !$0.walk } }
        var start: Date { legs.first!.startTime }
        var end: Date { legs.last!.endTime }
        var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
        var changes: Int { max(0, rides.count - 1) }
        var delayMin: Int { rides.first?.delayMin ?? 0 }
        var anyCancelled: Bool { rides.contains { $0.cancelled ?? false } }
    }

    // MARK: Calls

    static func nearby(_ c: CLLocationCoordinate2D) async throws -> [Place] {
        let places: [Place] = try await get("/api/v1/reverse-geocode", ["place": "\(c.latitude),\(c.longitude)", "type": "STOP"])
        return Array(places.filter { $0.stopId != nil }.prefix(8))
    }

    static func search(_ text: String, near: CLLocationCoordinate2D?) async throws -> [Place] {
        var q = ["text": text, "language": "de"]
        if let near { q["place"] = "\(near.latitude),\(near.longitude)" }
        async let apple = applePlaces(text, near: near)
        let stops = ((try? await get("/api/v1/geocode", q) as [Place]) ?? []).filter(inArea)
        // Apple Maps understands English, addresses and shops; stops it repeats are dropped.
        let extra = await apple.filter { a in !stops.contains { abs($0.lat - a.lat) < 0.002 && abs($0.lon - a.lon) < 0.002 } }
        return Array((stops.prefix(5) + extra).prefix(8))
    }

    /// Apple Maps search, run in the background; the route itself still comes from Transitous.
    private static func applePlaces(_ text: String, near: CLLocationCoordinate2D?) async -> [Place] {
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = text
        req.region = MKCoordinateRegion(center: near ?? .init(latitude: 52.45, longitude: 13.2), latitudinalMeters: 80_000, longitudinalMeters: 80_000)
        let items = (try? await MKLocalSearch(request: req).start())?.mapItems ?? []
        return items.map { i in
            Place(name: i.name ?? text, stopId: nil, lat: i.placemark.coordinate.latitude, lon: i.placemark.coordinate.longitude,
                  area: [i.placemark.thoroughfare, i.placemark.locality].compactMap { $0 }.joined(separator: ", "))
        }
        .filter(inArea)
    }

    /// One page of a stop's timetable. arrivals = arrivals instead of departures. Returns the cursor for the next (later) page.
    static func timetable(_ stopId: String, at: Date, arrivals: Bool, cursor: String?) async throws -> ([Departure], String?) {
        struct R: Decodable { let stopTimes: [Departure]; let nextPageCursor: String? }
        // direction=LATER: without it, arriveBy=true pages backwards from `at` (checked live).
        var q = ["stopId": stopId, "n": "100", "time": iso(at), "arriveBy": String(arrivals), "direction": "LATER", "language": "de"]
        if let cursor { q["pageCursor"] = cursor }
        let r: R = try await get("/api/v6/stoptimes", q)
        return (r.stopTimes, r.nextPageCursor)
    }

    static func departures(_ stopId: String, at: Date = .now) async throws -> [Departure] {
        struct R: Decodable { let stopTimes: [Departure] }
        let r: R = try await get("/api/v6/stoptimes", ["stopId": stopId, "n": "40", "time": iso(at), "language": "de"])
        return r.stopTimes
    }

    /// Bot mode filter -> MOTIS transitModes. nil = any.
    static let modeFilter: [(String, String?)] = [("Any", nil), ("Bus", "BUS"), ("Tram", "TRAM"), ("U-Bahn", "SUBWAY,METRO"),
        ("S-Bahn", "SUBURBAN"), ("Regional", "REGIONAL_RAIL,REGIONAL_FAST_RAIL"), ("ICE/IC", "HIGHSPEED_RAIL,LONG_DISTANCE,NIGHT_RAIL")]

    static func plan(from: Place, to: Place, at: Date = .now, arriveBy: Bool = false, modes: String? = nil) async throws -> [Journey] {
        struct R: Decodable { let itineraries: [Journey] }
        var q = ["fromPlace": from.planId, "toPlace": to.planId, "time": iso(at),
                 "arriveBy": String(arriveBy), "numItineraries": "5", "language": "de"]
        if let modes { q["transitModes"] = modes }
        let r: R = try await get("/api/v6/plan", q)
        return r.itineraries
    }

    /// Fresh live times for one ride leg: the vehicle's trip, cut to their stretch (provider.slice_leg).
    static func refresh(_ leg: Leg) async throws -> Leg {
        guard let id = leg.tripId else { return leg }
        let all = try await trip(id).legs.flatMap(\.stops)
        guard let a = all.firstIndex(where: { $0.stopId == leg.from.stopId }),
              let b = all.lastIndex(where: { $0.stopId == leg.to.stopId }), a < b else { return leg }
        var out = leg
        out.from = all[a]; out.to = all[b]
        out.intermediateStops = Array(all[(a + 1)..<b])
        out.startTime = all[a].time ?? leg.startTime
        out.endTime = all[b].time ?? leg.endTime
        out.cancelled = all[a].isCancelled || all[b].isCancelled
        return out
    }

    static func trip(_ tripId: String) async throws -> Journey {
        try await get("/api/v6/trip", ["tripId": tripId, "language": "de"])
    }

    // ponytail: two boxes, Berlin+Potsdam and Chemnitz, like provider.py; widen if they travel further.
    static func inArea(_ p: Place) -> Bool {
        (52.25...52.75).contains(p.lat) && (12.85...13.80).contains(p.lon) || (50.70...50.95).contains(p.lat) && (12.75...13.10).contains(p.lon)
    }

    /// MOTIS ignores times with fractional seconds; always send YYYY-MM-DDTHH:MM:SSZ.
    static func iso(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: d)
    }

    private static func get<T: Decodable>(_ path: String, _ query: [String: String]) async throws -> T {
        var c = URLComponents(string: base + path)!
        c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: c.url!, timeoutInterval: 12)
        req.setValue("us-app/1.0 (private, non-commercial)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .custom { d in
            let s = try d.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = s.contains(".") ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
            guard let date = f.date(from: s) else { throw DecodingError.dataCorrupted(.init(codingPath: d.codingPath, debugDescription: s)) }
            return date
        }
        return try dec.decode(T.self, from: data)
    }
}

enum Polyline {
    static func decode(_ s: String, precision: Int) -> [CLLocationCoordinate2D] {
        let factor = pow(10, Double(precision))
        var out: [CLLocationCoordinate2D] = [], lat = 0, lon = 0
        var bytes = Array(s.utf8)[...]
        func next() -> Int {
            var result = 0, shift = 0, b = 0
            repeat { b = Int(bytes.popFirst() ?? 63) - 63; result |= (b & 0x1F) << shift; shift += 5 } while b >= 0x20
            return result & 1 != 0 ? ~(result >> 1) : result >> 1
        }
        while !bytes.isEmpty {
            lat += next(); lon += next()
            out.append(.init(latitude: Double(lat) / factor, longitude: Double(lon) / factor))
        }
        return out
    }
}

/// Where they is relative to their stops, ported from ride.py. Returns alert keys: nLeft, next, off, wrongWay, missed.
struct RideTracker {
    enum Alert: Hashable { case nLeft, next, off, wrongWay, missed }
    static let atStopM = 120.0, getOffM = 500.0, jitterM = 50.0

    var stops: [Transit.Stop]
    var threshold = 3
    var nextIdx = 1
    var fired: Set<Alert> = []
    private var ref: Double?
    private var grows = 0

    init(stops: [Transit.Stop]) { self.stops = stops }

    var last: Int { stops.count - 1 }
    var stopsLeft: Int { last - nextIdx + 1 }

    static func dist(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
        CLLocation(latitude: a.0, longitude: a.1).distance(from: CLLocation(latitude: b.0, longitude: b.1))
    }

    private mutating func once(_ a: Alert) -> [Alert] { fired.insert(a).inserted ? [a] : [] }

    private mutating func progress() -> [Alert] {
        stopsLeft == 1 ? once(.next) : (2...max(2, threshold)).contains(stopsLeft) ? once(.nLeft) : []
    }

    private mutating func advance(_ idx: Int) {
        if idx > nextIdx { nextIdx = min(idx, last); ref = nil; grows = 0 }
    }

    mutating func onPosition(lat: Double, lon: Double) -> [Alert] {
        let d = Dictionary(uniqueKeysWithValues: (nextIdx...last).map { ($0, Self.dist((lat, lon), (stops[$0].lat, stops[$0].lon))) })
        var idx = d.min { $0.value < $1.value }!.key   // ponytail: nearest remaining stop; a looping route could jump ahead
        if idx < last && d[idx]! < Self.atStopM { idx += 1 }
        advance(idx)
        var keys = progress()
        let gap = Self.dist((stops[last - 1].lat, stops[last - 1].lon), (stops[last].lat, stops[last].lon))
        if nextIdx == last && d[last]! < min(Self.getOffM, 0.85 * gap) { return keys + once(.off) }
        // Past their stop: closer to the line beyond it than to it, and moving away.
        if nextIdx == last, fired.contains(.off), d[last]! > Self.getOffM { keys += once(.missed) }
        let target = d[nextIdx]!
        if ref == nil || target < ref! - Self.jitterM { ref = target; grows = 0 }
        else if target > ref! + Self.jitterM { ref = target; grows += 1 }
        if grows >= 2 && !fired.contains(.off) { keys += once(.wrongWay) }
        return keys
    }

    /// No GPS: progress by the vehicle's live stop times.
    mutating func onTime(_ now: Date) -> [Alert] {
        let idx = (1...last).first { (stops[$0].time ?? .distantPast) > now } ?? last
        advance(idx)
        var keys = progress()
        if let t = stops[last].time, now >= t.addingTimeInterval(-90) { keys += once(.off) }
        return keys
    }
}

/// Line badge: shape + label, never colour alone. S capsule, U square, Tram/Bus rounded, RE sharp.
struct LineBadge: View {
    let line: String
    let mode: Transit.Mode?

    var body: some View {
        let color: Color = switch mode { case .s: .modeS; case .u: .modeU; case .tram: .modeTram; case .bus: .modeBus; default: .modeRE }
        let radius: CGFloat = switch mode { case .s: 12; case .u: Radius.badgeU; case .tram, .bus: 7; default: 0 }
        Text(line).font(.system(size: 14, weight: .bold)).foregroundColor(.white)
            .padding(.horizontal, 7).frame(minWidth: 38, minHeight: 24)
            .background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct ModeBadge: View {
    let mode: Transit.Mode
    var body: some View {
        Text(mode.rawValue).font(.system(size: 11, weight: .bold)).foregroundColor(.white).padding(.horizontal, 5).frame(height: 18)
            .background(LineBadge.color(mode), in: RoundedRectangle(cornerRadius: mode == .s ? 9 : mode == .u ? 3 : mode == .re ? 0 : 5))
    }
}

extension LineBadge {
    static func color(_ m: Transit.Mode?) -> Color {
        switch m { case .s: .modeS; case .u: .modeU; case .tram: .modeTram; case .bus: .modeBus; default: .modeRE }
    }
}
