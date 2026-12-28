import SwiftUI
import MapKit

// MARK: Places to go: a shared map of spots in each other's cities

extension Spot {
    var coord: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

struct SpotsScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var region = MKCoordinateRegion(center: .init(latitude: 52.45, longitude: 13.2), latitudinalMeters: 60_000, longitudinalMeters: 60_000)
    @State private var been = false
    @State private var adding = false

    private var shown: [Spot] { model.spots.filter { $0.done == been } }

    var body: some View {
        VStack(spacing: 0) {
            Map(coordinateRegion: $region, annotationItems: shown) { s in
                MapAnnotation(coordinate: s.coord) {
                    Image(systemName: s.done ? "checkmark.circle.fill" : "mappin.circle.fill")
                        .font(.system(size: 28)).foregroundColor(s.from.ink)
                        .background(Circle().fill(Color.usSurface))
                        .accessibilityLabel(s.name)
                }
            }
            .frame(height: 280)
            Picker("Show", selection: $been) { Text("To go").tag(false); Text("Been there").tag(true) }
                .pickerStyle(.segmented).padding(16)
            List {
                if shown.isEmpty {
                    Text(been ? "Places you tick off show up here." : "Tap + to add a place you want to go together.")
                        .foregroundColor(.usInk2)
                }
                ForEach(shown) { s in row(s) }
            }
            .listStyle(.plain)
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("Places to go").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add place").foregroundColor(.usTint) }
        .sheet(isPresented: $adding) { AddSpotSheet { add($0) } }
        .onAppear { fit() }
        .onChange(of: been) { _ in fit() }
    }

    private func row(_ s: Spot) -> some View {
        Button { withAnimation { region.center = s.coord; region.span = .init(latitudeDelta: 0.03, longitudeDelta: 0.03) } } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(s.name).font(.body.weight(.semibold))
                if !s.note.isEmpty { Text(s.note).font(.subheadline) }
                Text("\(s.from == model.who ? "You" : s.from.name) · \(s.address)").font(.caption).foregroundColor(s.from.ink).lineLimit(1)
            }
        }
        .swipeActions(edge: .leading) {
            Button { toggle(s) } label: { Label(s.done ? "Not yet" : "Tick off", systemImage: s.done ? "arrow.uturn.left" : "checkmark") }.tint(.green)
        }
        .swipeActions(edge: .trailing) {
            if s.from == model.who { Button(role: .destructive) { delete(s) } label: { Label("Delete", systemImage: "trash") } }
        }
        .contextMenu {
            Button { toggle(s) } label: { Label(s.done ? "Not yet" : "Tick off", systemImage: "checkmark") }
            Button { MKMapItem(placemark: MKPlacemark(coordinate: s.coord)).openInMaps() } label: { Label("Open in Maps", systemImage: "map") }
            if s.from == model.who { Button(role: .destructive) { delete(s) } label: { Label("Delete", systemImage: "trash") } }
        }
    }

    /// Frames every shown pin; with none, centres on the other person (or me).
    private func fit() {
        let lats = shown.map(\.lat), lons = shown.map(\.lon)
        guard let a = lats.min(), let b = lats.max(), let c = lons.min(), let d = lons.max() else {
            if let p = model.partner.location ?? model.me.location { region.center = .init(latitude: p.lat, longitude: p.lon) }
            return
        }
        region = MKCoordinateRegion(center: .init(latitude: (a + b) / 2, longitude: (c + d) / 2),
                                    span: .init(latitudeDelta: max(b - a, 0.02) * 1.4, longitudeDelta: max(d - c, 0.02) * 1.4))
    }

    private func add(_ s: Spot) {
        model.spots.append(s)
        let fb = Sync.shared.backend as? FirebaseSync
        fb?.save("spots", s, id: s.id, new: true)
        fb?.send(.spot(s.name))
        been = false
        fit()
    }

    private func toggle(_ s: Spot) {
        guard let i = model.spots.firstIndex(where: { $0.id == s.id }) else { return }
        model.spots[i].done.toggle()
        (Sync.shared.backend as? FirebaseSync)?.save("spots", model.spots[i], id: s.id, new: false)
    }

    private func delete(_ s: Spot) {
        model.spots.removeAll { $0.id == s.id }
        (Sync.shared.backend as? FirebaseSync)?.remove("spots", id: s.id)
    }
}

private struct AddSpotSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let done: (Spot) -> Void
    @State private var query = ""
    @State private var nearThem = true
    @StateObject private var completer = PlaceCompleter()
    @State private var picked: MKMapItem?
    @State private var note = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Café, park, museum…", text: $query).autocorrectionDisabled()
                    Picker("Near", selection: $nearThem) { Text("Near \(model.who.partner.name)").tag(true); Text("Near you").tag(false) }
                        .pickerStyle(.segmented)
                }
                if let p = picked {
                    Section("Picked") {
                        Text(p.name ?? "").font(.body.weight(.semibold))
                        TextField("Why? (optional)", text: $note, axis: .vertical)
                    }
                }
                Section {
                    ForEach(completer.results, id: \.self) { c in
                        Button { Task { picked = await PlaceCompleter.resolve(c) } } label: { CompletionRow(c: c) }
                    }
                }
            }
            .navigationTitle("Add a place").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add") { add() }.disabled(picked == nil) }
            }
            .onChange(of: query) { _ in search() }
            .onChange(of: nearThem) { _ in search() }
        }
        .tint(.usTint)
    }

    /// Live suggestions near the chosen person (their city if we don't know where they are).
    private func search() {
        let p = nearThem ? model.partner : model.me
        let near = p.location.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        completer.update(near == nil && !p.city.isEmpty && query.count > 1 ? "\(query) \(p.city)" : query, near: near)
    }

    private static func address(_ i: MKMapItem) -> String {
        [i.placemark.thoroughfare, i.placemark.locality].compactMap { $0 }.joined(separator: ", ")
    }

    private func add() {
        guard let p = picked else { return }
        let c = p.placemark.coordinate
        done(Spot(from: model.who, name: p.name ?? "Place", address: Self.address(p), note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                  lat: c.latitude, lon: c.longitude))
        dismiss()
    }
}

// MARK: Apple Maps type-ahead, shared by every place search

/// Suggestions as you type (like the Maps app); a suggestion becomes a coordinate only when tapped.
@MainActor final class PlaceCompleter: NSObject, ObservableObject, @preconcurrency MKLocalSearchCompleterDelegate {
    @Published var results: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()
    /// Country around `near`. Apple's region limit isn't always honoured, so suggestions are trimmed to it.
    private var country: String?
    private var countryFor: CLLocation?

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func update(_ q: String, near: CLLocationCoordinate2D?) {
        if let near {
            let here = CLLocation(latitude: near.latitude, longitude: near.longitude)
            if countryFor.map({ $0.distance(from: here) > 100_000 }) ?? true {   // look the country up once per area
                countryFor = here
                Task {
                    let found = try? await CLGeocoder().reverseGeocodeLocation(here).first?.country
                    country = found
                    completerDidUpdateResults(completer)
                }
            }
            completer.region = MKCoordinateRegion(center: near, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
            // Only places around there; without this Apple mixes in same-named places worldwide.
            if #available(iOS 18.0, *) { completer.regionPriority = .required }
        } else {
            country = nil; countryFor = nil
            if #available(iOS 18.0, *) { completer.regionPriority = .default }
        }
        if q.trimmingCharacters(in: .whitespaces).count < 2 { completer.cancel(); results = [] } else { completer.queryFragment = q }
    }

    func clear() { completer.cancel(); results = [] }

    func completerDidUpdateResults(_ c: MKLocalSearchCompleter) {   // called on the main thread
        let local = country.map { name in c.results.filter { $0.subtitle.localizedCaseInsensitiveContains(name) } } ?? []
        results = Array((local.isEmpty ? c.results : local).prefix(8))
    }

    func completer(_ c: MKLocalSearchCompleter, didFailWithError error: Error) {}

    static func resolve(_ c: MKLocalSearchCompletion) async -> MKMapItem? {
        try? await MKLocalSearch(request: MKLocalSearch.Request(completion: c)).start().mapItems.first
    }
}

struct CompletionRow: View {
    let c: MKLocalSearchCompletion
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin").foregroundColor(.usInk2).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.title).fontWeight(.semibold).foregroundColor(.usInk)
                if !c.subtitle.isEmpty { Text(c.subtitle).font(.caption).foregroundColor(.usInk2).lineLimit(1) }
            }
        }
    }
}
