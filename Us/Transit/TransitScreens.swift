import SwiftUI
import MapKit

/// A6 Nearby and A7 Search: departure boards, opened from the planner.
struct DeparturesScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var query = ""
    @State private var results: [Transit.Place] = []
    @State private var nearby: [Transit.Place] = []
    @State private var homeMinutes: Int?
    @State private var searching = false
    @AppStorage("recentStops") private var recentData = Data()

    private var here: CLLocationCoordinate2D? { LocationPermission.shared.location?.coordinate }
    private var recent: [RecentStop] { (try? JSONDecoder().decode([RecentStop].self, from: recentData)) ?? [] }
    private var home: Transit.Place? {
        let d = UserDefaults.standard
        return d.double(forKey: "homeLat") == 0 ? nil : Transit.Place(name: "Home", stopId: nil, lat: d.double(forKey: "homeLat"), lon: d.double(forKey: "homeLon"))
    }

    var body: some View {
            List {
                Section {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundColor(.usInk2)
                        TextField("Search a stop", text: $query).submitLabel(.search)
                        if searching { Button("Cancel") { query = ""; searching = false }.foregroundColor(.usTint) }
                    }
                    .padding(.horizontal, 12).frame(height: 46)
                    .background(Color.usFill, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                    .onChange(of: query) { q in searching = !q.isEmpty; Task { await search(q) } }

                }
                .listRowSeparator(.hidden)

                if searching {
                    Section("Stops") {
                        ForEach(results) { p in
                            NavigationLink { StopBoard(place: p).onAppear { remember(p) } } label: { placeRow(p, highlight: query) }
                        }
                    }
                    if !recent.isEmpty {
                        Section("Recent") {
                            ForEach(recent, id: \.stopId) { r in
                                NavigationLink { StopBoard(place: r.place) } label: { Label(r.name, systemImage: "clock") }
                            }
                        }
                    }
                } else {
                    Section {
                        ForEach(nearby) { p in
                            NavigationLink { StopBoard(place: p) } label: { placeRow(p, highlight: nil) }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.usBg.ignoresSafeArea())
            .foregroundColor(.usInk)
            .navigationTitle("Departures")
            .task { await loadNearby() }
            .refreshable { await loadNearby() }
    }

    private func placeRow(_ p: Transit.Place, highlight: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(p.name).font(.body.weight(.semibold))
                HStack(spacing: 4) {
                    ForEach(p.modes, id: \.self) { ModeBadge(mode: $0) }
                    if !p.area.isEmpty { Text(p.area).font(.subheadline).foregroundColor(.usInk2) }
                }
            }
            Spacer()
            if highlight == nil, let here {
                let m = Int(RideTracker.dist((here.latitude, here.longitude), (p.lat, p.lon)) * 1.3 / 80)
                Text("\(max(1, m)) min").font(.subheadline).foregroundColor(.usInk2)
            }
        }
        .padding(.vertical, 4)
    }

    private func loadNearby() async {
        LocationPermission.shared.requestWhenInUseAuthorization()
        guard let here = await LocationPermission.here() else { return }
        nearby = (try? await Transit.nearby(here)) ?? nearby
        if let home, let from = nearby.first, let j = try? await Transit.plan(from: from, to: home).first {
            homeMinutes = Int(j.end.timeIntervalSinceNow / 60)
            if let first = j.rides.first, let id = first.from.stopId {
                Store.save(WidgetHome(stopId: id, stopName: first.from.name, lines: [first.line]), "widgetHome")
            }
        }
    }

    private func search(_ q: String) async {
        guard q.count >= 2 else { results = []; return }
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard q == query else { return }
        results = (try? await Transit.search(q, near: here)) ?? []
    }

    private func remember(_ p: Transit.Place) {
        guard let id = p.stopId else { return }
        var r = recent.filter { $0.stopId != id }
        r.insert(RecentStop(name: p.name, stopId: id, lat: p.lat, lon: p.lon), at: 0)
        recentData = (try? JSONEncoder().encode(Array(r.prefix(5)))) ?? Data()
    }
}

struct RecentStop: Codable {
    let name: String, stopId: String, lat: Double, lon: Double
    var place: Transit.Place { .init(name: name, stopId: stopId, lat: lat, lon: lon) }
}

// MARK: A8–A12 Stop board

struct StopBoard: View {
    let place: Transit.Place
    @State private var deps: [Transit.Departure] = []
    @State private var state = LoadState.loading
    @State private var updated = Date.now
    @State private var filter: Transit.Mode?
    @State private var line: String?

    enum LoadState { case loading, loaded, failed }

    private var shown: [Transit.Departure] {
        deps.filter { (filter == nil || $0.group == filter) && (line == nil || $0.line == line) && ($0.place.time ?? .distantPast) > .now.addingTimeInterval(-60) }
    }
    private var withinHour: [Transit.Departure] { shown.filter { ($0.place.time ?? .distantFuture) < .now.addingTimeInterval(3600) } }
    private var anyLive: Bool { deps.contains { $0.isLive } }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            List {
                Section {
                    header
                    if state == .loaded && !deps.isEmpty { filters }
                    if state == .loaded && !anyLive && !deps.isEmpty { timetableBanner }
                }
                .listRowSeparator(.hidden)

                switch state {
                case .loading:
                    ForEach(0..<5, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 8).fill(Color.usFill).frame(height: 44).listRowSeparator(.hidden)
                    }
                case .failed:
                    errorView.listRowSeparator(.hidden)
                case .loaded:
                    if withinHour.isEmpty { emptyView.listRowSeparator(.hidden) }
                    ForEach(withinHour) { d in
                        NavigationLink {
                            if d.isCancelled { DisruptionScreen(stop: place, departure: d, board: deps) } else { TripScreen(departure: d, boarding: place) }
                        } label: { DepartureRow(d: d) }
                    }
                }
            }
            .listStyle(.plain)
        }
        .scrollContentBackground(.hidden)
        .background(Color.usBg.ignoresSafeArea())
        .foregroundColor(.usInk)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .task {
            while !Task.isCancelled {   // refresh about every 30 s while open
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                await load()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(place.name).font(.largeTitle.bold())
            if state == .loading {
                Text("Getting live times…").font(.subheadline).foregroundColor(.usInk2)
            } else if anyLive {
                HStack(spacing: 6) {
                    Circle().fill(Color.usLive).frame(width: 8, height: 8)
                    Text("Live").foregroundColor(.usLive).fontWeight(.semibold)
                    Text("· updated \(Overlap.hhmm(updated, TimeZone.current.identifier))").foregroundColor(.usInk2)
                }
                .font(.subheadline)
            } else if state == .loaded && !deps.isEmpty {
                Text("Timetable only").font(.subheadline.weight(.semibold)).foregroundColor(.usSched)
            }
            NavigationLink { TimetableScreen(place: place) } label: {
                Label("Full timetable", systemImage: "calendar.day.timeline.left").font(.subheadline.weight(.semibold))
            }
            .foregroundColor(.usTint)
            Button {
                let item = MKMapItem(placemark: MKPlacemark(coordinate: place.coordinate))
                item.name = place.name
                item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
            } label: {
                Label("Walk there\(walkMinutes.map { " · \($0) min" } ?? "")", systemImage: "figure.walk").font(.subheadline.weight(.semibold))
            }
            .foregroundColor(.usTint).buttonStyle(.borderless)
        }
    }

    private var walkMinutes: Int? {
        LocationPermission.shared.location.map { max(1, Int($0.distance(from: CLLocation(latitude: place.lat, longitude: place.lon)) * 1.3 / 80)) }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", filter == nil && line == nil) { filter = nil; line = nil }
                ForEach(Transit.Mode.allCases.filter { m in deps.contains { $0.group == m } }, id: \.self) { m in
                    chip(m.rawValue, filter == m) { filter = m; line = nil }
                }
                Menu {
                    ForEach(Array(Set(deps.map(\.line))).sorted(), id: \.self) { l in Button(l) { line = l; filter = nil } }
                } label: {
                    HStack(spacing: 4) { Text(line ?? "Line"); Image(systemName: "chevron.down").font(.caption) }.chip()
                }
            }
        }
    }

    private func chip(_ t: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.subheadline.weight(on ? .semibold : .medium)).foregroundColor(on ? .usOnTint : .usInk)
                .padding(.horizontal, 16).frame(height: 36).background(on ? Color.usTint : Color.usFill, in: Capsule())
        }
        .buttonStyle(.borderless)
    }

    private var timetableBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash")
            Text("Live times aren’t loading. Real times may differ.").font(.subheadline)
            Spacer()
            Button { Task { await load() } } label: { Label("Retry", systemImage: "arrow.clockwise") }
                .font(.subheadline.weight(.semibold)).foregroundColor(.usTint).buttonStyle(.borderless)
        }
        .padding(12).background(Color.usFill, in: RoundedRectangle(cornerRadius: Radius.field))
    }

    private var errorView: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.slash").font(.largeTitle).foregroundColor(.usInk3)
            Text("Live times aren’t loading. Real times may differ.").multilineTextAlignment(.center)
            Button { Task { await load() } } label: { Label("Retry", systemImage: "arrow.clockwise") }
                .foregroundColor(.usTint).buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Image(systemName: "moon").font(.largeTitle).foregroundColor(.usInk3)
            Text("Nothing leaves in the next hour").font(.title3.weight(.semibold))
            if let first = shown.first, let t = first.place.time {
                Text("First \(first.group.map { $0 == .tram ? "tram" : $0 == .bus ? "bus" : "train" } ?? "one") is the \(first.line), at \(Overlap.hhmm(t, TimeZone.current.identifier)).")
                    .foregroundColor(.usInk2)
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }

    private func load() async {
        guard let id = place.stopId else { state = .failed; return }
        do {
            deps = await VBB.enrich(try await Transit.departures(id), stopId: id)
            updated = .now
            state = .loaded
        } catch {
            if deps.isEmpty { state = .failed }
        }
    }
}

/// DepartureRow(line:, direction:, planned:, live:, platform:, state:)
struct DepartureRow: View {
    let d: Transit.Departure

    var body: some View {
        let mins = Int(((d.place.time ?? .now).timeIntervalSinceNow / 60).rounded(.down))
        let zone = TimeZone.current.identifier
        HStack(spacing: 12) {
            LineBadge(line: d.line, mode: d.group)
            VStack(alignment: .leading, spacing: 3) {
                Text(d.headsign ?? "").font(.title3.weight(.semibold)).lineLimit(1)
                HStack(spacing: 4) {
                    if d.place.delayMin > 0, let p = d.place.planned, let t = d.place.time {
                        Text(Overlap.hhmm(p, zone)).strikethrough().foregroundColor(.usInk3)
                        Text(Overlap.hhmm(t, zone))
                        Text("+\(d.place.delayMin)").foregroundColor(.usDelay).fontWeight(.semibold)
                    } else if let t = d.place.time {
                        Text(Overlap.hhmm(t, zone))
                    }
                    if !d.isLive && !d.isCancelled { Text("Scheduled").foregroundColor(.usSched) }
                    if let track = d.place.track { Text("· \(d.group == .bus || d.group == .tram ? "Stand" : "Platform") \(track)") }
                }
                .font(.subheadline).foregroundColor(.usInk2)
            }
            Spacer()
            if d.isCancelled {
                Text("Cancelled").font(.footnote.weight(.bold)).foregroundColor(.white)
                    .padding(.horizontal, 8).frame(height: 24).background(Color.usCancel, in: RoundedRectangle(cornerRadius: 6))
            } else {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(max(0, mins))").font(.boardMinutes).monospacedDigit()
                    HStack(spacing: 2) {
                        Image(systemName: d.isLive ? "dot.radiowaves.left.and.right" : "clock").font(.system(size: 10))
                        Text(d.isLive ? "min" : "sched")
                    }
                    .font(.caption).foregroundColor(d.isLive ? .usLive : .usSched)
                }
                .padding(.horizontal, d.isLive ? 0 : 6)
                .overlay { if !d.isLive { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.usSched, style: StrokeStyle(lineWidth: 1, dash: [3])) } }
            }
        }
        .padding(.vertical, 6)
        .opacity(d.isCancelled ? 0.75 : 1)
    }
}

// MARK: A12 Disruption

struct DisruptionScreen: View {
    let stop: Transit.Place
    let departure: Transit.Departure
    let board: [Transit.Departure]
    @State private var options: [Transit.Journey] = []
    @State private var trip: TripSession?

    var body: some View {
        let zone = TimeZone.current.identifier
        let nextSame = board.first { $0.line == departure.line && !$0.isCancelled && ($0.place.time ?? .distantPast) > (departure.place.time ?? .now) }
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack { LineBadge(line: departure.line, mode: departure.group); Text("Cancelled").fontWeight(.bold).foregroundColor(.usCancel) }
                    Text("The \(departure.place.planned.map { Overlap.hhmm($0, zone) } ?? "") to \(departure.headsign ?? "") won’t run").font(.title2.bold())
                    Text("No reason given yet.\(nextSame.flatMap { n in n.place.time.map { " The next \(n.line) is at \(Overlap.hhmm($0, zone))." } } ?? "")")
                        .foregroundColor(.usInk2)
                }
            }
            Section("Get there another way") {
                ForEach(Array(options.enumerated()), id: \.element.id) { i, j in
                    NavigationLink { JourneyScreen(journey: j) { trip = $0 } } label: {
                        OptionRow(index: i, journey: j, ticket: UserDefaults.standard.string(forKey: "ticket") ?? "Deutschlandticket")
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle(stop.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $trip) { TripLiveScreen(session: $0) }
        .task {
            guard let trip = try? await Transit.trip(departure.tripId), let last = trip.legs.last?.to else { return }
            let dest = Transit.Place(name: last.name, stopId: last.stopId, lat: last.lat, lon: last.lon)
            options = (try? await Transit.plan(from: stop, to: dest)) ?? []
        }
    }
}
