import SwiftUI

/// Full timetable for a stop, like VBB's Fahrplan: any day and time, departures or arrivals,
/// filter by line and direction, as a list (live today) or the classic hour grid for one line.
struct TimetableScreen: View {
    let place: Transit.Place
    @State private var arrivals = false
    @State private var day = Date.now
    @State private var grid = false
    @State private var line: String?
    @State private var direction: String?
    @State private var rows: [Transit.Departure] = []
    @State private var cursor: String?
    @State private var loading = false
    @State private var failed = false

    private var berlin: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: TripText.zone)!; return c }
    private var isToday: Bool { berlin.isDateInToday(day) }

    private func planned(_ d: Transit.Departure) -> Date? {
        arrivals ? (d.place.scheduledArrival ?? d.place.arrival) : (d.place.scheduledDeparture ?? d.place.departure)
    }

    private var lines: [String] { Array(Set(rows.map(\.line))).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
    private var directions: [String] { Array(Set(rows.filter { $0.line == line }.compactMap(\.headsign))).sorted() }
    private var shown: [Transit.Departure] {
        rows.filter { (line == nil || $0.line == line) && (direction == nil || $0.headsign == direction) }
    }

    var body: some View {
        List {
            Section {
                Picker("", selection: $arrivals) { Text("Departures").tag(false); Text("Arrivals").tag(true) }.pickerStyle(.segmented)
                DatePicker(grid ? "Day" : "From", selection: $day, displayedComponents: grid ? [.date] : [.date, .hourAndMinute])
                HStack {
                    Menu {
                        Button("All lines") { line = nil; direction = nil; grid = false }
                        ForEach(lines, id: \.self) { l in Button(l) { line = l; direction = nil } }
                    } label: { filterLabel(line ?? "All lines") }
                    if line != nil {
                        Menu {
                            Button("Both directions") { direction = nil }
                            ForEach(directions, id: \.self) { d in Button(d) { direction = d } }
                        } label: { filterLabel(direction.map { "→ \($0)" } ?? "Both directions") }
                    }
                }
                if line != nil {
                    Picker("", selection: $grid) { Text("List").tag(false); Text("Timetable").tag(true) }.pickerStyle(.segmented)
                }
            }
            .listRowSeparator(.hidden)

            if failed && rows.isEmpty {
                Text("Timetable isn’t loading right now. Try again in a minute.").foregroundColor(.usInk2)
            } else if grid, let line {
                gridSections(line)
            } else {
                Section {
                    ForEach(shown) { d in
                        NavigationLink { TripScreen(departure: d, boarding: place) } label: { TimetableRow(d: d, arrivals: arrivals, live: isToday) }
                    }
                    if loading { ProgressView().frame(maxWidth: .infinity) }
                    else if cursor != nil { Button("Later") { Task { await more() } }.foregroundColor(.usTint).frame(maxWidth: .infinity) }
                } footer: {
                    if !isToday { Text("Planned times. Live delays show on the day.") }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.usBg.ignoresSafeArea())
        .foregroundColor(.usInk)
        .navigationTitle(place.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(arrivals)\(day.timeIntervalSince1970)\(grid)") { await load() }
    }

    private func filterLabel(_ t: String) -> some View {
        HStack(spacing: 4) { Text(t).lineLimit(1); Image(systemName: "chevron.down").font(.caption) }.chip()
    }

    // MARK: Hour grid (one line; one grid per direction unless one is picked)

    @ViewBuilder private func gridSections(_ line: String) -> some View {
        let mine = rows.filter { $0.line == line }
        let dirs = direction.map { [$0] } ?? Array(Set(mine.compactMap(\.headsign))).sorted()
        ForEach(dirs, id: \.self) { dir in
            Section {
                let byHour = Dictionary(grouping: mine.filter { $0.headsign == dir }) { berlin.component(.hour, from: planned($0) ?? day) }
                ForEach(byHour.keys.sorted(), id: \.self) { h in
                    HStack(alignment: .top, spacing: 14) {
                        Text(String(format: "%02d", h)).font(.body.monospacedDigit().weight(.bold))
                            .foregroundColor(isToday && berlin.component(.hour, from: .now) == h ? .usTint : .usInk)
                            .frame(width: 28, alignment: .leading)
                        FlowLayout(spacing: 10) {
                            ForEach(byHour[h]!.sorted { (planned($0) ?? .distantPast) < (planned($1) ?? .distantPast) }) { d in
                                Text(String(format: "%02d", berlin.component(.minute, from: planned(d) ?? day)))
                                    .font(.body.monospacedDigit())
                                    .strikethrough(d.isCancelled)
                                    .foregroundColor(d.isCancelled ? .usCancel : .usInk)
                            }
                        }
                    }
                }
            } header: {
                HStack { LineBadge(line: line, mode: mine.first?.group); Text("\(arrivals ? "from" : "→") \(dir)").font(.subheadline.weight(.semibold)) }
            } footer: {
                Text("\(day.formatted(.dateTime.weekday(.wide).day().month())) · planned times").font(.footnote)
            }
        }
        if loading { ProgressView().frame(maxWidth: .infinity) }
    }

    // MARK: Loading

    private func load() async {
        guard let id = place.stopId else { failed = true; return }
        loading = true
        failed = false
        defer { loading = false }
        // Grid: the whole day from 00:00 Berlin. List: from the chosen time.
        let start = grid ? berlin.startOfDay(for: day) : day
        do {
            var (page, next) = try await Transit.timetable(id, at: start, arrivals: arrivals, cursor: nil)
            rows = isToday && !arrivals && !grid ? await VBB.enrich(page, stopId: id) : page
            cursor = next
            if grid {
                let end = berlin.date(byAdding: .day, value: 1, to: start)!
                // ponytail: up to 15 pages (~1500 stop times) covers a full day at a big station.
                for _ in 0..<15 {
                    guard let c = next, (rows.last?.place.time ?? end) < end else { break }
                    (page, next) = try await Transit.timetable(id, at: start, arrivals: arrivals, cursor: c)
                    rows += page
                    cursor = next
                }
                rows = rows.filter { (planned($0) ?? end) < end }
            }
        } catch {
            failed = true
        }
    }

    private func more() async {
        guard let id = place.stopId, let c = cursor else { return }
        loading = true
        defer { loading = false }
        if let (page, next) = try? await Transit.timetable(id, at: day, arrivals: arrivals, cursor: c) {
            rows += page
            cursor = next
        }
    }
}

struct TimetableRow: View {
    let d: Transit.Departure
    let arrivals: Bool
    let live: Bool

    var body: some View {
        let zone = TripText.zone
        let p = d.place
        let plan = arrivals ? (p.scheduledArrival ?? p.arrival) : (p.scheduledDeparture ?? p.departure)
        let real = arrivals ? (p.arrival ?? p.scheduledArrival) : (p.departure ?? p.scheduledDeparture)
        let late = live && (plan.flatMap { a in real.map { b in b.timeIntervalSince(a) >= 60 } } ?? false)
        HStack(spacing: 12) {
            VStack(alignment: .trailing, spacing: 0) {
                if late, let plan { Text(Overlap.hhmm(plan, zone)).strikethrough().font(.caption).foregroundColor(.usInk3) }
                Text(Overlap.hhmm((live ? real : plan) ?? .now, zone))
                    .font(.body.monospacedDigit().weight(.semibold))
                    .foregroundColor(late ? .usDelay : .usInk)
            }
            .frame(width: 50, alignment: .trailing)
            LineBadge(line: d.line, mode: d.group)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(arrivals ? "from " : "")\(arrivals ? (d.tripFrom?.name ?? d.headsign ?? "") : (d.headsign ?? ""))").lineLimit(1)
                HStack(spacing: 6) {
                    if let t = d.place.track { Text("\(d.group == .bus || d.group == .tram ? "Stand" : "Platform") \(t)") }
                    if d.isCancelled { Text("Cancelled").fontWeight(.bold).foregroundColor(.usCancel) }
                    else if live && d.isLive { Text("live").foregroundColor(.usLive) }
                }
                .font(.caption).foregroundColor(.usInk2)
            }
        }
        .opacity(d.isCancelled ? 0.7 : 1)
    }
}
