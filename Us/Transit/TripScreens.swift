import SwiftUI
import MapKit
import UserNotifications

// MARK: A13 Trip: the full run

struct TripScreen: View {
    let departure: Transit.Departure
    let boarding: Transit.Place
    @State private var trip: Transit.Journey?
    @State private var expanded = false
    @State private var wake: WakeSession?

    var body: some View {
        let zone = TimeZone.current.identifier
        let stops = trip?.legs.first?.stops ?? []
        let from = stops.firstIndex { $0.stopId == boarding.stopId || $0.name == boarding.name } ?? 0
        List {
            if let leg = trip?.legs.first {
                RouteMap(path: leg.path, stops: leg.stops).frame(height: 260).listRowInsets(EdgeInsets())
            }
            Section {
                HStack {
                    LineBadge(line: departure.line, mode: departure.group)
                    Text(departure.headsign ?? "").font(.title2.bold())
                    Spacer()
                    if departure.place.delayMin > 0 { Text("+\(departure.place.delayMin) min").foregroundColor(.usDelay).fontWeight(.semibold) }
                }
            }
            Section {
                let visible = expanded || stops.count < 9 ? Array(stops.indices) : Array(stops.indices.prefix(from + 4)) + [stops.count - 1]
                ForEach(visible, id: \.self) { i in
                    if !expanded && stops.count >= 9 && i == stops.count - 1 && stops.count - 1 > from + 4 {
                        Button { expanded = true } label: {
                            Label("\(stops.count - 1 - (from + 4)) more stops", systemImage: "chevron.down").font(.subheadline).foregroundColor(.usInk2)
                        }
                    }
                    TimelineStop(stop: stops[i], zone: zone, past: (stops[i].time ?? .distantFuture) < .now,
                                 isDestination: false, canGetOff: i > from && (stops[i].time ?? .distantPast) > .now) {
                        let s = stops[i]
                        wake = WakeSession(place: .init(name: s.name, stopId: s.stopId, lat: s.lat, lon: s.lon))
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.usBg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task { trip = try? await Transit.trip(departure.tripId) }
        .sheet(item: $wake) { WakeLiveScreen(session: $0) }
    }
}

/// TimelineStop(name:, planned:, live:, phase:, isDestination:)
struct TimelineStop: View {
    let stop: Transit.Stop
    let zone: String
    let past: Bool
    let isDestination: Bool
    var canGetOff = false
    var getOff: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .trailing, spacing: 0) {
                if stop.delayMin > 0, let p = stop.planned { Text(Overlap.hhmm(p, zone)).strikethrough().foregroundColor(.usInk3).font(.caption) }
                if let t = stop.time { Text(Overlap.hhmm(t, zone)).font(.subheadline.monospacedDigit()) }
            }
            .frame(width: 48, alignment: .trailing)
            Circle().fill(past ? Color.usInk3 : Color.usInk).frame(width: 10, height: 10)
            Text(stop.name).font(.body.weight(isDestination ? .bold : .regular)).strikethrough(stop.isCancelled)
            Spacer()
            if isDestination {
                Label("Getting off", systemImage: "checkmark").font(.footnote.weight(.semibold)).foregroundColor(.usTint)
            } else if canGetOff {
                Button("Get off here", action: getOff).font(.footnote.weight(.semibold)).foregroundColor(.usTint).buttonStyle(.borderless)
            }
        }
        .foregroundColor(past ? .usInk3 : .usInk)
    }
}

struct RouteMap: View {
    let path: [CLLocationCoordinate2D]
    let stops: [Transit.Stop]

    var body: some View {
        RouteMapView(path: path.isEmpty ? stops.map { .init(latitude: $0.lat, longitude: $0.lon) } : path)
    }
}

/// MapKit polyline map (iOS 16 SwiftUI Map has no overlays).
struct RouteMapView: UIViewRepresentable {
    let path: [CLLocationCoordinate2D]

    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView()
        m.delegate = context.coordinator
        m.showsUserLocation = true
        m.isRotateEnabled = false
        return m
    }

    func updateUIView(_ m: MKMapView, context: Context) {
        guard context.coordinator.drawn != path.count else { return }
        context.coordinator.drawn = path.count
        m.removeOverlays(m.overlays)
        guard !path.isEmpty else { return }
        let line = MKPolyline(coordinates: path, count: path.count)
        m.addOverlay(line)
        m.setVisibleMapRect(line.boundingMapRect, edgePadding: UIEdgeInsets(top: 30, left: 30, bottom: 30, right: 30), animated: false)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var drawn = -1
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let r = MKPolylineRenderer(overlay: overlay)
            r.strokeColor = UIColor(Color.usTint)
            r.lineWidth = 6
            r.lineCap = .round
            return r
        }
    }
}

// MARK: A19 Ticket

struct TicketScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ticket") private var ticket = "Deutschlandticket"
    @State private var bright = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button { bright.toggle(); UIScreen.main.brightness = bright ? 1 : 0.5 } label: {
                Label("Brightness up", systemImage: "sun.max")
            }
            .foregroundColor(.usTint)
            Text(ticket).font(.largeTitle.bold())
            Text(model.who.name).font(.title2)
            Button { UIApplication.shared.open(URL(string: "shoebox://")!) } label: {
                VStack(spacing: 10) {
                    Image(systemName: "qrcode").font(.system(size: 80))
                    Text("Ticket code from your provider’s Wallet pass").font(.footnote).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
                .background(Color.usSurface, in: RoundedRectangle(cornerRadius: Radius.widget, style: .continuous))
            }
            .foregroundColor(.usInk)
            row("Valid", Date.now.formatted(.dateTime.month(.wide).year()))
            row("Class", "2nd")
            row("Covers", "All local and regional trains, trams and buses in Germany")
            Text("Bring photo ID too, in case you’re asked.").font(.footnote).foregroundColor(.usInk2)
            Spacer()
        }
        .padding(24)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .onDisappear { if bright { UIScreen.main.brightness = 0.5 } }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) { Text(k).foregroundColor(.usInk2).frame(width: 70, alignment: .leading); Text(v) }
    }
}
