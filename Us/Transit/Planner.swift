import SwiftUI
import MapKit

// MARK: Saved and recent places (bot: /save, 🕘 recents)

struct PlaceRec: Codable, Hashable {
    let name: String, lat: Double, lon: Double, stopId: String?
    var place: Transit.Place { .init(name: name, stopId: stopId, lat: lat, lon: lon) }
    init(_ p: Transit.Place, name: String? = nil) { self.name = name ?? p.name; lat = p.lat; lon = p.lon; stopId = p.stopId }
}

enum Places {
    static let here = "My location"

    static var saved: [String: PlaceRec] {
        var s = (UserDefaults.standard.data(forKey: "savedPlaces")).flatMap { try? JSONDecoder().decode([String: PlaceRec].self, from: $0) } ?? [:]
        let d = UserDefaults.standard
        if s["Home"] == nil, d.double(forKey: "homeLat") != 0 {   // home from setup
            s["Home"] = PlaceRec(.init(name: "Home", stopId: nil, lat: d.double(forKey: "homeLat"), lon: d.double(forKey: "homeLon")))
        }
        return s
    }

    static func save(_ p: Transit.Place, as name: String) {
        var s = saved
        s[name] = PlaceRec(p, name: name)
        let data = try? JSONEncoder().encode(s)
        UserDefaults.standard.set(data, forKey: "savedPlaces")
        if let data { Task { @MainActor in (Sync.shared.backend as? FirebaseSync)?.savePlaces(data) } }
    }

    static var recent: [PlaceRec] {
        (UserDefaults.standard.data(forKey: "recentPlaces")).flatMap { try? JSONDecoder().decode([PlaceRec].self, from: $0) } ?? []
    }

    /// Last 4 picked places, newest first. Saved places and "my location" are skipped.
    static func remember(_ p: Transit.Place) {
        guard p.name != here, !saved.keys.contains(where: { $0.lowercased() == p.name.lowercased() }) else { return }
        let r = [PlaceRec(p)] + recent.filter { $0.name != p.name }
        UserDefaults.standard.set(try? JSONEncoder().encode(Array(r.prefix(4))), forKey: "recentPlaces")
    }

    static func emoji(_ name: String) -> String { ["home": "🏠", "uni": "🎓", "work": "💼"][name.lowercased()] ?? "⭐" }

    @MainActor static func current() -> Transit.Place? {
        LocationPermission.shared.location.map { .init(name: here, stopId: nil, lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
    }
}

// MARK: Planner (bot: /trip, /home, typing a stop = wake)

struct TransitScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var from: Transit.Place?          // nil = my location
    @State private var to: Transit.Place?
    @State private var modeIdx = 0
    @State private var when = 0                      // 0 now, 1 in 15 min, 2 depart at, 3 arrive by
    @State private var time = Date.now.addingTimeInterval(1800)
    @State private var options: [Transit.Journey] = []
    @State private var lastOne: Transit.Journey?
    @State private var state = Load.idle
    @State private var picking: PickTarget?
    @State private var trip: TripSession?
    @State private var wake: WakeSession?
    @AppStorage("ticket") private var ticket = "Deutschlandticket"
    @AppStorage("savedPlaces") private var savedPlaces: Data?   // redraws quick picks when a place is saved

    enum Load { case idle, loading, none, failed, noLocation, done }
    enum PickTarget: String, Identifiable { case from, to, wake, timetable; var id: String { rawValue } }

    var body: some View {
        NavigationStack {
            List {
                if let trip, !trip.finished { activeRow("🧭 Trip to \(trip.destination) in progress") { showTrip = true } }
                if let wake, !wake.finished { activeRow("🔔 Watching for \(wake.place.name)") { showWake = true } }

                Section { route }
                if to == nil { Section { quickPicks } }
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Transit.modeFilter.indices, id: \.self) { i in
                                chip(Transit.modeFilter[i].0, modeIdx == i) { modeIdx = i }
                            }
                        }
                    }
                    Picker("When", selection: $when) {
                        Text("Now").tag(0); Text("In 15 min").tag(1); Text("Depart at").tag(2); Text("Arrive by").tag(3)
                    }
                    .pickerStyle(.segmented)
                    if when >= 2 { DatePicker(when == 3 ? "Arrive by" : "Depart at", selection: $time, displayedComponents: [.hourAndMinute, .date]) }
                    PrimaryButton("Find trips") { Task { await plan() } }
                        .disabled(to == nil).opacity(to == nil ? 0.45 : 1)
                        .listRowSeparator(.hidden)
                }
                .listRowSeparator(.hidden)

                results

                Section {
                    Button { picking = .wake } label: {
                        Label("Get me off at a stop", systemImage: "bell.badge").fontWeight(.semibold)
                    }
                    NavigationLink { DisruptionsScreen() } label: { Label("Disruptions at your stops", systemImage: "exclamationmark.triangle") }
                    Button { picking = .timetable } label: { Label("Timetable for a stop", systemImage: "calendar.day.timeline.left") }
                    NavigationLink { DeparturesScreen() } label: { Label("Departures near me", systemImage: "list.bullet.rectangle") }
                    NavigationLink { TicketScreen() } label: { Label("Ticket · \(ticket)", systemImage: "ticket") }
                } footer: {
                    Text("“Get me off” alerts you before any stop, no route needed: handy if you fall asleep on the train.")
                }
            }
            .listStyle(.insetGrouped)
            .tint(.usTint)
            .scrollContentBackground(.hidden)
            .background(Color.usBg.ignoresSafeArea())
            .foregroundColor(.usInk)
            .navigationTitle("Transit")
            .sheet(item: $picking) { target in
                PlaceSheet(title: target == .from ? "Where from?" : target == .to ? "Where to?" : target == .timetable ? "Which stop?" : "Where do you get off?",
                           allowHere: target == .from) { p in
                    picking = nil
                    switch target {
                    case .from: from = p.name == Places.here ? nil : p
                    case .to: to = p; Task { await plan() }
                    case .wake: wake?.end(); wake = WakeSession(place: p); showWake = true
                    case .timetable: timetableStop = p
                    }
                }
            }
            .sheet(isPresented: $showTrip) { if let trip { TripLiveScreen(session: trip) } }
            .sheet(isPresented: $showWake) { if let wake { WakeLiveScreen(session: wake) } }
            .onAppear(perform: homeFromSiri)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in homeFromSiri() }
            .navigationDestination(isPresented: Binding(get: { timetableStop != nil }, set: { if !$0 { timetableStop = nil } })) {
                if let t = timetableStop { TimetableScreen(place: t) }
            }
            .navigationDestination(for: Transit.Journey.self) { j in JourneyScreen(journey: j) { s in trip?.end(); trip = s; showTrip = true } }
        }
    }

    @State private var showTrip = false
    @State private var timetableStop: Transit.Place?
    @State private var showWake = false

    private func homeFromSiri() {
        guard UserDefaults.standard.bool(forKey: "pendingHome"), let home = Places.saved["Home"] else { return }
        UserDefaults.standard.set(false, forKey: "pendingHome")
        from = nil; to = home.place; when = 0
        Task { await plan() }
    }

    private func activeRow(_ text: String, _ open: @escaping () -> Void) -> some View {
        Button(action: open) { HStack { Text(text).fontWeight(.semibold); Spacer(); Text("Open").foregroundColor(.usTint) } }
            .foregroundColor(.usInk)
    }

    private var route: some View {
        HStack {
            VStack(spacing: 0) {
                field(from?.name ?? "📍 My location", dot: .usInk) { picking = .from }
                Hairline()
                field(to?.name ?? "Where to?", dot: .usTint, placeholder: to == nil) { picking = .to }
            }
            Button {
                let a = from ?? Places.current()
                from = to; to = a
                Task { await plan() }
            } label: { Image(systemName: "arrow.up.arrow.down") }
            .buttonStyle(.borderless)
        }
    }

    private func field(_ text: String, dot: Color, placeholder: Bool = false, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack { Circle().fill(dot).frame(width: 8, height: 8); Text(text).foregroundColor(placeholder ? .usInk3 : .usInk); Spacer() }
                .frame(height: 44)
        }
        .buttonStyle(.borderless)
    }

    /// Saved places and recents as one-tap destinations; Home goes straight there (bot /home).
    private var quickPicks: some View {
        _ = savedPlaces   // read it so SwiftUI redraws when a place is saved
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Places.saved.keys.sorted { $0 == "Home" || ($1 != "Home" && $0 < $1) }, id: \.self) { name in
                    chip("\(Places.emoji(name)) \(name)", false) { from = nil; to = Places.saved[name]!.place; Task { await plan() } }
                }
                ForEach(Places.recent, id: \.self) { r in chip("🕘 \(r.name)", false) { to = r.place; Task { await plan() } } }
            }
        }
    }

    @ViewBuilder private var results: some View {
        switch state {
        case .idle: EmptyView()
        case .loading: Section { ProgressView().frame(maxWidth: .infinity) }
        case .none: Section { Text("No connection found for that time. Try another time.").foregroundColor(.usInk2) }
        case .failed: Section { Text("Transit data is unavailable right now, try again in a minute.").foregroundColor(.usInk2) }
        case .noLocation: Section { Text("Can’t find your location. Allow location for Us in Settings, or pick a start point.").foregroundColor(.usInk2) }
        case .done:
            Section(when == 3 ? "Options arriving by \(TripText.hm(time))" : "Your options") {
                ForEach(Array(options.enumerated()), id: \.element.id) { i, j in
                    NavigationLink(value: j) { OptionRow(index: i, journey: j, ticket: ticket) }
                }
                if options.flatMap(\.rides).contains(where: TripText.night) {
                    Text("🌙 Night service: lines run less often at this hour\(options.count < 2 ? ", and there are few connections." : ".")")
                        .font(.footnote).foregroundColor(.usInk2)
                }
                if let lastOne { Text(TripText.lastHome(lastOne)).font(.footnote.weight(.semibold)).foregroundColor(.usDelay) }
            }
        }
    }

    private func chip(_ t: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.subheadline.weight(on ? .semibold : .medium)).foregroundColor(on ? .usOnTint : .usInk)
                .padding(.horizontal, 14).frame(height: 36).background(on ? Color.usTint : Color.usFill, in: Capsule())
        }
        .buttonStyle(.borderless)
    }

    private func plan() async {
        guard let to else { return }
        if from == nil { _ = await LocationPermission.here() }   // make sure there's a fresh fix
        guard let origin = from ?? Places.current() else {
            LocationPermission.shared.requestWhenInUseAuthorization()
            state = .noLocation
            return
        }
        Places.remember(to)
        state = .loading
        let t = when == 1 ? Date.now.addingTimeInterval(900) : when >= 2 ? time : .now
        do {
            var js = try await Transit.plan(from: origin, to: to, at: t, arriveBy: when == 3, modes: Transit.modeFilter[modeIdx].1)
            js = when == 3 ? js.filter { $0.end <= t }.sorted { $0.start > $1.start } : js.filter { $0.start >= t.addingTimeInterval(-60) }
            options = Array(js.prefix(3))
            state = options.isEmpty ? .none : .done
            // Late at night: is the first option the last one?
            lastOne = nil
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: TripText.zone)!
            if let first = options.first, cal.component(.hour, from: first.start) >= 22 || cal.component(.hour, from: first.start) < 2 {
                let later = (try? await Transit.plan(from: origin, to: to, at: first.start.addingTimeInterval(60))) ?? []
                if later.first.map({ $0.start.timeIntervalSince(first.start) > 90 * 60 }) ?? true { lastOne = first }
            }
        } catch {
            state = .failed
        }
    }
}

struct OptionRow: View {
    let index: Int
    let journey: Transit.Journey
    let ticket: String

    var body: some View {
        let j = journey
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(TripText.hm(j.start)) → \(TripText.hm(j.end))").font(.title3.bold()).monospacedDigit()
                Spacer()
                Text("\(j.minutes) min · \(TripText.changes(j))\(TripText.warn(j) ? " ⚠️" : "")").font(.subheadline.weight(.semibold))
            }
            FlowLayout(spacing: 6) {
                if j.rides.isEmpty { Text("🚶 walk only").font(.subheadline) }
                ForEach(Array(j.rides.enumerated()), id: \.offset) { i, leg in
                    HStack(spacing: 4) {
                        if i > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundColor(.usInk3) }
                        LineBadge(line: leg.line, mode: leg.group)
                        if leg.isCancelled { Text("cancelled").font(.caption.weight(.bold)).foregroundColor(.usCancel) }
                        else if leg.delayMin > 0 { Text("+\(leg.delayMin)").font(.caption.weight(.bold)).foregroundColor(.usDelay) }
                    }
                }
            }
            let leave = Int(j.start.timeIntervalSinceNow / 60)
            HStack {
                Text(TripText.ticketLine(j, ticket: ticket)).font(.caption).foregroundColor(.usInk2)
                Spacer()
                if leave >= 0 && leave < 30 { Text("leave in \(leave) min").font(.caption.weight(.semibold)).foregroundColor(.usTint) }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: Place picker (bot: 📍 location button, saved, 🕘 recents, "Which one?")

struct PlaceSheet: View {
    let title: String
    let allowHere: Bool
    let picked: (Transit.Place) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("savedPlaces") private var savedPlaces: Data?   // redraws the stars after a save
    @State private var q = ""
    @State private var results: [Transit.Place] = []
    @StateObject private var completer = PlaceCompleter()
    @State private var saving: Transit.Place?
    @State private var saveName = ""

    private var here: CLLocationCoordinate2D? { LocationPermission.shared.location?.coordinate }

    var body: some View {
        NavigationStack {
            List {
                if q.isEmpty {
                    if allowHere {
                        Button { pick(Places.current() ?? .init(name: Places.here, stopId: nil, lat: 0, lon: 0)) } label: {
                            Label("My current location", systemImage: "location.fill")
                        }
                        .disabled(Places.current() == nil)
                    }
                    let saved = Places.saved
                    if !saved.isEmpty {
                        Section("Saved") {
                            ForEach(saved.keys.sorted(), id: \.self) { n in
                                Button("\(Places.emoji(n)) \(n)") { pick(saved[n]!.place) }
                            }
                        }
                    }
                    if !Places.recent.isEmpty {
                        Section("Recent") {
                            ForEach(Places.recent, id: \.self) { r in row(r.place, icon: "clock") }
                        }
                    }
                } else {
                    let stops = results.filter { $0.stopId != nil }
                    if !stops.isEmpty {
                        Section("Stops") { ForEach(stops) { p in row(p, icon: "tram") } }
                    }
                    Section(completer.results.isEmpty ? "" : "Places") {
                        ForEach(completer.results, id: \.self) { c in
                            Button { Task { await pickCompletion(c) } } label: { CompletionRow(c: c) }
                        }
                    }
                }
            }
            .foregroundColor(.usInk)
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "Stop or address")
            .onChange(of: q) { text in
                completer.update(text, near: here)
                Task {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard text == q, text.count >= 2 else { return }
                    results = (try? await Transit.search(text, near: here)) ?? []
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .alert("Save place", isPresented: Binding(get: { saving != nil }, set: { if !$0 { saving = nil } })) {
                TextField("Name, e.g. Uni", text: $saveName)
                Button("Save") { if let p = saving, !saveName.isEmpty { Places.save(p, as: saveName) }; saving = nil }
                Button("Cancel", role: .cancel) { saving = nil }
            }
        }
    }

    /// Name, then area · modes · distance, like the bot's candidate list.
    private func pickCompletion(_ c: MKLocalSearchCompletion) async {
        guard let item = await PlaceCompleter.resolve(c) else { return }
        let at = item.placemark.coordinate
        pick(Transit.Place(name: c.title, stopId: nil, lat: at.latitude, lon: at.longitude, area: c.subtitle))
    }

    private func row(_ p: Transit.Place, icon: String) -> some View {
        HStack(spacing: 12) {
            Button { pick(p) } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon).foregroundColor(.usInk2).frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).fontWeight(.semibold)
                        Text(detail(p)).font(.footnote).foregroundColor(.usInk2)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            if p.name != Places.here {
                Menu {
                    ForEach(["Home", "Uni", "Work"], id: \.self) { n in Button("Save as \(Places.emoji(n)) \(n)") { Places.save(p, as: n) } }
                    Button("Save as…") { saveName = ""; saving = p }
                } label: { Image(systemName: isSaved(p) ? "star.fill" : "star").foregroundColor(.usTint).frame(width: 32, height: 32) }
                .accessibilityLabel(isSaved(p) ? "Saved" : "Save place")
            }
        }
        .buttonStyle(.borderless)
    }

    private func isSaved(_ p: Transit.Place) -> Bool {
        _ = savedPlaces   // read it so SwiftUI redraws when it changes
        return Places.saved.values.contains { abs($0.lat - p.lat) < 1e-5 && abs($0.lon - p.lon) < 1e-5 }
    }

    private func detail(_ p: Transit.Place) -> String {
        var parts = [p.area, p.modes.map(\.rawValue).joined(separator: ", ")]
        if let here {
            let d = RideTracker.dist((here.latitude, here.longitude), (p.lat, p.lon))
            parts.append(d < 1000 ? "\(Int(d)) m" : String(format: "%.1f km", d / 1000))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func pick(_ p: Transit.Place) { picked(p) }
}

// MARK: The plan: map + steps (bot: plan_text, pins, walk buttons)

struct JourneyScreen: View {
    @EnvironmentObject var model: AppModel
    let journey: Transit.Journey
    let start: (TripSession) -> Void
    @State private var share = false
    @AppStorage("ticket") private var ticket = "Deutschlandticket"

    var body: some View {
        let j = journey
        List {
            JourneyMap(journey: j).frame(height: 300).listRowInsets(EdgeInsets())
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(TripText.hm(j.start)) → \(TripText.hm(j.end))").font(.largeTitle.bold()).monospacedDigit()
                    Text("\(j.minutes) min · \(TripText.changes(j))").foregroundColor(.usInk2)
                }
            }
            Section("Step by step") {
                ForEach(TripText.steps(j)) { step in
                    VStack(alignment: .leading, spacing: 6) {
                        if step.kind == .ride {
                            let leg = j.legs[step.legIndex]
                            HStack { LineBadge(line: leg.line, mode: leg.group); Text(step.lines[0].split(separator: " ", maxSplits: 1).last.map(String.init) ?? "").fontWeight(.semibold) }
                            ForEach(step.lines.dropFirst(), id: \.self) { Text($0).font(.subheadline) }
                        } else {
                            ForEach(step.lines, id: \.self) { Text($0).font(.subheadline) }
                        }
                        if step.kind == .walk {
                            let to = j.legs[step.legIndex].to
                            Button { walkThere(to) } label: { Label("Walk there", systemImage: "figure.walk").font(.subheadline.weight(.semibold)) }
                                .buttonStyle(.borderless).foregroundColor(.usTint)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            Section {
                Text(TripText.ticketLine(j, ticket: ticket))
                Text(TripText.ticketNote).font(.footnote).foregroundColor(.usInk2)
                Toggle("Share this trip with \(model.who.partner.name)", isOn: $share).tint(.usTint)
                PrimaryButton("Start trip") {
                    let s = TripSession(journey: j)
                    s.shared = share
                    start(s)
                }
                .listRowSeparator(.hidden)
            } footer: {
                Text("You’ll get “leave now”, delay and platform alerts, then stop-by-stop alerts once you’re on board.")
            }
        }
        .foregroundColor(.usInk)
        .scrollContentBackground(.hidden)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("Your trip")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func walkThere(_ s: Transit.Stop) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: s.lat, longitude: s.lon)))
        item.name = s.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }
}

/// Whole-journey map: walking dashed, each line in its colour, pins at board / change / get off.
struct JourneyMap: UIViewRepresentable {
    let journey: Transit.Journey
    var me: CLLocationCoordinate2D? = nil

    final class LegLine: MKPolyline { var color = UIColor.gray; var dashed = false }

    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView()
        m.delegate = context.coordinator
        m.showsUserLocation = true
        m.isRotateEnabled = false
        return m
    }

    func updateUIView(_ m: MKMapView, context: Context) {
        guard context.coordinator.drawn != journey.id else { return }
        context.coordinator.drawn = journey.id
        m.removeOverlays(m.overlays)
        m.removeAnnotations(m.annotations.filter { !($0 is MKUserLocation) })
        var rect = MKMapRect.null
        for leg in journey.legs {
            var pts = leg.path
            if pts.isEmpty { pts = leg.stops.map { .init(latitude: $0.lat, longitude: $0.lon) } }
            let line = LegLine(coordinates: pts, count: pts.count)
            line.dashed = leg.walk
            line.color = leg.walk ? UIColor(Color.usInk2) : UIColor(LineBadge.color(leg.group))
            m.addOverlay(line)
            rect = rect.union(line.boundingMapRect)
        }
        let rides = journey.rides
        for (k, leg) in rides.enumerated() {
            pin(m, leg.from, "\(k == 0 ? "Board" : "Change"): \(leg.from.name)", "\(TripText.label(leg)) \(leg.line) → \(leg.headsign ?? "")")
            if k == rides.count - 1 || rides[k + 1].from.stopId != leg.to.stopId {
                pin(m, leg.to, "Get off: \(leg.to.name)", "\(TripText.label(leg)) \(leg.line)")
            }
        }
        if !rect.isNull { m.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 40, left: 30, bottom: 40, right: 30), animated: false) }
    }

    private func pin(_ m: MKMapView, _ s: Transit.Stop, _ title: String, _ sub: String) {
        let a = MKPointAnnotation()
        a.coordinate = .init(latitude: s.lat, longitude: s.lon)
        a.title = title
        a.subtitle = sub + (s.track.map { " · \($0)" } ?? "")
        m.addAnnotation(a)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var drawn: String?
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let r = MKPolylineRenderer(overlay: overlay)
            if let l = overlay as? LegLine {
                r.strokeColor = l.color
                r.lineWidth = l.dashed ? 4 : 6
                if l.dashed { r.lineDashPattern = [2, 8] }
            }
            r.lineCap = .round
            return r
        }
    }
}

// MARK: Live trip and wake screens

struct TripLiveScreen: View {
    @ObservedObject var session: TripSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section { status }
                JourneyMap(journey: session.journey, me: session.here).frame(height: 220).listRowInsets(EdgeInsets())
                Section("Updates") {
                    ForEach(session.feed.reversed()) { f in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(f.text).font(.subheadline)
                            Text(TripText.hm(f.at)).font(.caption2).foregroundColor(.usInk3)
                        }
                    }
                }
                Section { Toggle("Share this trip", isOn: $session.shared).tint(.usTint) }
            }
            .foregroundColor(.usInk)
            .scrollContentBackground(.hidden)
            .background(Color.usBg.ignoresSafeArea())
            .navigationTitle("To \(session.destination)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Hide") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(session.finished ? "Done" : "End trip") { session.end(); dismiss() }.foregroundColor(.usTint)
                }
            }
        }
    }

    @ViewBuilder private var status: some View {
        if session.finished {
            Text("🎉 Trip finished").font(.title2.bold())
        } else if let leg = session.currentLeg {
            TimelineView(.periodic(from: .now, by: 15)) { _ in
                VStack(alignment: .leading, spacing: 10) {
                    HStack { LineBadge(line: leg.line, mode: leg.group); Text("towards \(leg.headsign ?? "?")").font(.headline) }
                    if let t = session.tracker {
                        Text("Your stop is in").foregroundColor(.usInk2)
                        Text(t.stopsLeft <= 1 ? "next" : "\(t.stopsLeft) stops").font(.rideHero).tracking(-3)
                        Text("Get off at \(leg.to.name)\(TripText.platform(leg, leg.to)) · arrives \(TripText.hm(leg.endTime))").foregroundColor(.usInk2)
                    } else {
                        let mins = Int((leg.startTime.timeIntervalSinceNow / 60).rounded(.down))
                        Text(mins > 0 ? "Departs in \(mins) min" : "Departing now").font(.title.bold())
                        Text("\(TripText.hm(leg.startTime))\(TripText.delay(leg)) from \(leg.from.name)\(TripText.platform(leg, leg.from))").foregroundColor(.usInk2)
                        PrimaryButton("I’m on the \(TripText.vehicle(leg)) \(TripText.emoji(leg))") { session.board() }
                    }
                }
            }
        } else {
            Text("Walk to \(session.destination)").font(.title2.bold())
        }
    }
}

struct WakeLiveScreen: View {
    @ObservedObject var session: WakeSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(session.place.name).font(.title2.bold())
                        if let d = session.distance {
                            Text(d < 1000 ? "\(Int(d)) m away" : String(format: "%.1f km away", d / 1000)).font(.rideHero).minimumScaleFactor(0.4).lineLimit(1)
                        } else {
                            Text("Waiting for your location…").foregroundColor(.usInk2)
                        }
                        if let eta = session.eta { Text("about \(eta) min").foregroundColor(.usInk2) }
                    }
                }
                Section("Updates") { ForEach(session.feed.reversed()) { Text($0.text).font(.subheadline) } }
            }
            .foregroundColor(.usInk)
            .scrollContentBackground(.hidden)
            .background(Color.usBg.ignoresSafeArea())
            .navigationTitle("Get me off")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Hide") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(session.finished ? "Done" : "Stop") { session.end(); dismiss() }.foregroundColor(.usTint) }
            }
        }
    }
}
