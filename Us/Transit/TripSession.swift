import Foundation
import CoreLocation

/// A message in the trip feed: the same lines the bot used to send, also posted as notifications.
struct FeedItem: Identifiable { let id = UUID(); let at = Date.now; let text: String }

/// A live trip, from "leave now" to "trip finished". Ported from bot.py: pre_tick, countdown, start_ride, ride_tick, leg_done.
@MainActor final class TripSession: NSObject, ObservableObject, Identifiable, CLLocationManagerDelegate {
    let id = UUID()
    @Published var journey: Transit.Journey
    @Published var rideIdx: Int?              // the ride leg we're waiting for or on
    @Published var tracker: RideTracker?      // set while on board
    @Published var feed: [FeedItem] = []
    @Published var here: CLLocationCoordinate2D?
    @Published var finished = false
    @Published var shared = false { didSet { updateShare() } }
    static let threshold = 3

    private let manager = CLLocationManager()
    private var timer: Timer?
    private var sent: Set<String> = []
    private var lastFix: Date?
    private var staleTold = false, dataStaleTold = false, nearTold = false

    init(journey: Transit.Journey) {
        self.journey = journey
        super.init()
        rideIdx = nextRide(after: -1)
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        post("🧭 Trip started: \(TripText.hm(journey.start)) → \(TripText.hm(journey.end)) · \(journey.minutes) min · \(TripText.changes(journey))", notify: false)
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in Task { @MainActor in await self?.tick() } }
        Task { await tick() }
        RideActivity.start(self)
        if Self.autoShare(to: journey.legs.last!.to) { shared = true; updateShare() }   // observers don't fire in init
    }

    /// Trips to places the person chose in Settings are shared without asking each time.
    static func autoShare(to s: Transit.Stop) -> Bool {
        let names = Set(UserDefaults.standard.stringArray(forKey: "autoSharePlaces") ?? [])
        return Places.saved.contains { names.contains($0.key) && RideTracker.dist(($0.value.lat, $0.value.lon), (s.lat, s.lon)) < 300 }
    }

    var currentLeg: Transit.Leg? { rideIdx.map { journey.legs[$0] } }
    var onBoard: Bool { tracker != nil }
    var destination: String { TripText.name(journey.legs.last!.to) }

    private func nextRide(after i: Int) -> Int? { journey.legs.indices.first { $0 > i && !journey.legs[$0].walk } }
    private var gpsFresh: Bool { (lastFix ?? .distantPast) > .now.addingTimeInterval(-60) }

    // MARK: Before boarding: watch for changes, count down to leaving

    private func tick() async {
        if tracker != nil { await rideTick(); return }
        guard let i = rideIdx, Date.now < journey.legs[i].startTime.addingTimeInterval(120) else { return }
        await refresh(i)
        countdown(i)
    }

    private func refresh(_ i: Int) async {
        let old = journey.legs[i]
        do {
            let new = try await Transit.refresh(old)
            dataStaleTold = false
            var legs = journey.legs
            legs[i] = new
            journey = Transit.Journey(legs: legs)
            let changes = TripText.changes(old: old, new: new)
            if !changes.isEmpty {
                sent.subtract(["10", "now", "late"])   // re-run the countdown against the new departure
                post("⚠️ Your trip changed\n" + changes.joined(separator: "\n"))
            }
        } catch {
            if !dataStaleTold { dataStaleTold = true; post(TripText.dataStale) }
        }
    }

    private func countdown(_ i: Int) {
        let leg = journey.legs[i]
        guard !leg.isCancelled else { return }
        let walkS: Double
        if gpsFresh, let here {
            walkS = RideTracker.dist((here.latitude, here.longitude), (leg.from.lat, leg.from.lon)) * 1.3 / 1.3
        } else {
            walkS = journey.legs[..<i].filter(\.walk).reduce(0) { $0 + $1.seconds }
        }
        guard walkS >= 60 else { return }      // they's at the stop already
        let mins = leg.startTime.addingTimeInterval(-walkS - 120).timeIntervalSinceNow / 60
        if gpsFresh && Date.now.addingTimeInterval(walkS) > leg.startTime {
            if sent.insert("late").inserted { post(TripText.cantMake(leg)) }
        } else if mins <= 1 && !sent.contains("now") {
            sent.formUnion(["now", "10"]); post(TripText.leaveNow(leg))
        } else if mins > 1 && mins <= 10 && sent.insert("10").inserted {
            post(TripText.leaveIn(Int(mins.rounded()), leg))
        }
    }

    // MARK: On board

    func board() {
        guard let leg = currentLeg else { return }
        let stops = leg.stops.enumerated().filter { $0.offset == 0 || $0.offset == leg.stops.count - 1 || !$0.element.isCancelled }.map(\.element)
        tracker = RideTracker(stops: stops)
        tracker?.threshold = Self.threshold
        post(TripText.boardingCheck(leg) + "\n\n" + TripText.tracking(leg, threshold: Self.threshold), notify: false)
        RideActivity.update(self)
    }

    private func rideTick() async {
        guard let i = rideIdx, var t = tracker else { return }
        if let fresh = try? await Transit.refresh(journey.legs[i]) {
            var legs = journey.legs
            legs[i] = fresh
            journey = Transit.Journey(legs: legs)
            // Keep progress by stop id while taking the new live times.
            let nextId = t.stops[min(t.nextIdx, t.last)].stopId
            t.stops = fresh.stops.enumerated().filter { $0.offset == 0 || $0.offset == fresh.stops.count - 1 || !$0.element.isCancelled }.map(\.element)
            t.nextIdx = t.stops.firstIndex { $0.stopId == nextId } ?? min(t.nextIdx, t.last)
            tracker = t
        }
        if !gpsFresh {
            if !staleTold { staleTold = true; post(TripText.gpsStale) }
            handle([], mutate: { $0.onTime(.now) })
        }
    }

    private func handle(_ alerts: [RideTracker.Alert], mutate: ((inout RideTracker) -> [RideTracker.Alert])? = nil) {
        var keys = alerts
        if let mutate, var t = tracker { keys = mutate(&t); tracker = t }
        guard let leg = currentLeg, let t = tracker else { return }
        let eta = t.stops.last?.time.map { max(0, Int(($0.timeIntervalSinceNow / 60).rounded())) }
        for k in keys {
            post(TripText.alert(k, leg, stopsLeft: t.stopsLeft, eta: eta))
            if k == .off { legDone(); return }
        }
        RideActivity.update(self)
    }

    private func legDone() {
        guard let done = rideIdx else { return }
        tracker = nil
        sent = []
        nearTold = false
        rideIdx = nextRide(after: done)
        if let next = rideIdx {
            post(TripText.steps(journey, from: done + 1, to: next + 1).flatMap(\.lines).joined(separator: "\n"))
            RideActivity.update(self)
        } else {
            let rest = TripText.steps(journey, from: done + 1).flatMap(\.lines)
            post((rest + [TripText.finished]).joined(separator: "\n"))
            end()
        }
    }

    // MARK: Location

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in self.fix(c) }
    }

    /// Shared trips: position is always their GPS. Arrival is hybrid: while GPS follows the planned route,
    /// the plan's live arrival (accurate to the minute); once they's off it (another bus, walking away),
    /// an estimate from how fast they's actually closing in on the destination.
    private lazy var approach = WakeTracker(lat: journey.legs.last!.to.lat, lon: journey.legs.last!.to.lon)
    private var lastShared = Date.distantPast
    nonisolated static let offPlanM = 500.0

    /// Is this GPS fix within `offPlanM` of the route (leg shapes, or stops where there's no shape)?
    nonisolated static func onPlan(_ c: CLLocationCoordinate2D, _ j: Transit.Journey) -> Bool {
        j.legs.contains { leg in
            let pts = leg.path.isEmpty ? leg.stops.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) } : leg.path
            return pts.contains { RideTracker.dist((c.latitude, c.longitude), ($0.latitude, $0.longitude)) < offPlanM }
        }
    }

    private func shareFix(_ c: CLLocationCoordinate2D) {
        let (_, eta) = approach.onPosition(lat: c.latitude, lon: c.longitude, at: .now)
        guard shared, Date.now.timeIntervalSince(lastShared) >= 30, var trip = AppModel.shared.me.trip else { return }
        lastShared = .now
        trip.lat = c.latitude; trip.lon = c.longitude
        if Self.onPlan(c, journey) {
            trip.arrival = max(journey.end, .now)
            trip.line = currentLeg?.line ?? trip.line
        } else {
            trip.arrival = eta.map { Date.now.addingTimeInterval(Double($0) * 60) } ?? max(journey.end, .now)
        }
        AppModel.shared.me.trip = trip
    }

    private func fix(_ c: CLLocationCoordinate2D) {
        here = c
        lastFix = .now
        staleTold = false
        shareFix(c)
        if tracker != nil {
            handle([], mutate: { $0.onPosition(lat: c.latitude, lon: c.longitude) })
        } else if let leg = currentLeg, !nearTold {
            let d = RideTracker.dist((c.latitude, c.longitude), (leg.from.lat, leg.from.lon))
            if d < 150 {
                nearTold = true
                post("📍 You're \(Int(d)) m from \(leg.from.name)\(TripText.platform(leg, leg.from)).")
            }
        }
    }

    // MARK: Feed, sharing, end

    private func post(_ text: String, notify: Bool = true) {
        feed.append(FeedItem(text: text))
        guard notify else { return }
        let lines = text.split(separator: "\n", maxSplits: 1).map(String.init)
        Notify.now(lines[0], lines.count > 1 ? lines[1] : "")
    }

    private func updateShare() {
        let model = AppModel.shared
        if shared {
            if model.me.trip == nil { model.record("Trip shared · \(currentLeg?.line ?? "") to \(destination)") }
            model.me.shares.trips = true
            let last = journey.rides.last
            model.me.trip = SharedTrip(line: currentLeg?.line ?? "", destination: destination, arrival: journey.end,
                                       lat: here?.latitude, lon: here?.longitude,
                                       tripId: last?.tripId, fromStopId: last?.from.stopId, toStopId: last?.to.stopId)
        } else {
            model.me.trip = nil
        }
    }

    func end() {
        finished = true
        timer?.invalidate()
        manager.stopUpdatingLocation()
        RideActivity.end()
        if shared { AppModel.shared.me.trip = nil }
    }
}

// MARK: Wake: "tell me when to get off at X" (no route needed)

/// Distance + smoothed approach speed, ported from ride.py wake_on_position.
struct WakeTracker {
    static let soonM = 1500.0, soonS = 240.0, offM = 500.0, offS = 110.0, speedMinS = 20.0, speedMax = 45.0
    let lat: Double, lon: Double
    var fired: Set<String> = []
    var last: (d: Double, t: Date)?
    var ref: (d: Double, t: Date)?
    var speed = 0.0

    /// Returns "soon" then "off"; each once. "off" swallows a pending "soon".
    mutating func onPosition(lat: Double, lon: Double, at: Date) -> ([String], Int?) {
        let d = RideTracker.dist((lat, lon), (self.lat, self.lon))
        last = (d, at)
        if let r = ref {
            let dt = at.timeIntervalSince(r.t)
            if dt >= Self.speedMinS {
                let v = max(0, (r.d - d) / dt)
                if v <= Self.speedMax { speed = speed == 0 ? v : 0.7 * speed + 0.3 * v }
                ref = last
            }
        } else { ref = last }
        let eta = speed > 1 ? d / speed : nil
        var keys: [String] = []
        if !fired.contains("off") && (d <= Self.offM || (eta ?? .infinity) <= Self.offS) { keys = ["off"] }
        else if !fired.contains("soon") && !fired.contains("off") && (d <= Self.soonM || (eta ?? .infinity) <= Self.soonS) { keys = ["soon"] }
        fired.formUnion(keys)
        return (keys, eta.map { Int(($0 / 60).rounded()) })
    }
}

@MainActor final class WakeSession: NSObject, ObservableObject, Identifiable, CLLocationManagerDelegate {
    let id = UUID()
    let place: Transit.Place
    @Published var feed: [FeedItem] = []
    @Published var distance: Double?
    @Published var eta: Int?
    @Published var finished = false
    private var tracker: WakeTracker
    private let manager = CLLocationManager()
    private var timer: Timer?
    private let since = Date.now
    private var told: Set<String> = []

    init(place: Transit.Place) {
        self.place = place
        tracker = WakeTracker(lat: place.lat, lon: place.lon)
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        feed.append(FeedItem(text: "✅ OK, you’ll get an alert when to get off at \(place.name)."))
        timer = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
    }

    private func tick() {
        let t = Date.now
        if t.timeIntervalSince(since) > 3 * 3600 { say("⏹ Stopped watching after 3 hours."); end(); return }
        if tracker.last == nil, t.timeIntervalSince(since) >= 90, told.insert("nudge").inserted {
            say("📍 Still no location, so no alert yet. Check that location is allowed for Us.")
        } else if let l = tracker.last, t.timeIntervalSince(l.t) > 120, told.insert("lost").inserted {
            say("📡 Lost your location (tunnel?). Watch the stop names until it's back.")
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in self.fix(c) }
    }

    private func fix(_ c: CLLocationCoordinate2D) {
        told.remove("lost")
        let (keys, eta) = tracker.onPosition(lat: c.latitude, lon: c.longitude, at: .now)
        distance = tracker.last?.d
        self.eta = eta
        for k in keys { say(TripText.wakeAlert(soon: k == "soon", place.name, eta: eta)) }
        if keys.contains("off") { end() }
    }

    private func say(_ text: String) {
        feed.append(FeedItem(text: text))
        let lines = text.split(separator: "\n", maxSplits: 1).map(String.init)
        Notify.now(lines[0], lines.count > 1 ? lines[1] : "")
    }

    func end() { finished = true; timer?.invalidate(); manager.stopUpdatingLocation() }
}
