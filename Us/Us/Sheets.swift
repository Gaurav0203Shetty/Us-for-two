import SwiftUI
import MapKit

// MARK: A3 Start sharing: how long?

struct StartSharingSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var choice = 0

    private var endOfDay: Date { Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: .now)! }
    private var options: [(String, String, Date, String)] {
        let hour = Date.now.addingTimeInterval(3600)
        return [("1 hour", "until \(Overlap.hhmm(hour, model.me.timeZone))", hour, "for 1 hour"),
                ("Until end of day", "until 23:59", endOfDay, "until end of day"),
                ("Until I stop", "a banner stays on while you share", .distantFuture, "until stopped")]
    }

    var body: some View {
        let partner = model.who.partner
        VStack(alignment: .leading, spacing: 0) {
            Text("Share with \(partner.name) for…").font(.title2.bold())
            Text("\(partner.they.capitalized) \(partner.verb("sees", "see")) your dot on the map. Nothing else.").font(.body).foregroundColor(.usInk2).padding(.top, 6)
            VStack(spacing: 10) {
                ForEach(options.indices, id: \.self) { i in
                    ChoiceRow(title: options[i].0, detail: options[i].1, selected: choice == i) { choice = i }
                }
            }
            .padding(.top, 20)
            Spacer(minLength: 16)
            PrimaryButton("Share") {
                let o = options[choice]
                model.startSharing(until: o.2, label: o.3)
                dismiss()
            }
            QuietButton("Not now") { dismiss() }
        }
        .padding(24)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
    }
}

// MARK: A2 Partner asked to share

struct AskReceivedSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let answered: () -> Void

    var body: some View {
        let partner = model.who.partner
        VStack(alignment: .leading, spacing: 0) {
            Text(partner.name).font(.body.weight(.semibold))
            Text(Overlap.hhmm(.now, model.partner.timeZone)).font(.heroTime).tracking(-4)
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                Text(String(partner.name.prefix(1))).font(.title2.bold()).foregroundColor(.white)
                    .frame(width: 48, height: 48).background(partner.color, in: Circle())
                Text("\(partner.name) asked to see where you are").font(.title2.bold())
                Text("It’s just a question. Nothing is shared unless you say yes.").foregroundColor(.usInk2)
                HStack(spacing: 10) {
                    Button { answered(); dismiss() } label: {
                        Text("Not now").font(.body.weight(.semibold)).foregroundColor(.usInk)
                            .frame(maxWidth: .infinity, minHeight: 54).background(Color.usFill, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
                    }
                    PrimaryButton("Share 1 hour") {
                        model.startSharing(until: .now.addingTimeInterval(3600), label: "for 1 hour")
                        answered(); dismiss()
                    }
                }
                .padding(.top, 8)
            }
            .padding(20)
            .background(Color.usSurface, in: RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous))
            Text("With “Not now” \(partner.they) just \(partner.verb("keeps", "keep")) seeing “Not sharing”. \(partner.they.capitalized) \(partner.verb("isn’t", "aren’t")) told you said no.")
                .font(.footnote).foregroundColor(.usInk2).padding(.top, 14)
        }
        .padding(24)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
    }
}

// MARK: S1 / S2 Status

struct StatusSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownWords", store: Store.defaults) private var ownWords = ""
    @State private var what = "Free"
    @State private var kind = Status.Kind.free
    @State private var length = 1          // index into durations
    @State private var then = "Busy"
    @State private var writing = false
    @State private var draft = ""

    /// One-tap statuses. Busy ones block the "Both free" window; the rest don't.
    static let presets: [(String, Status.Kind)] = [
        ("Free", .free), ("Busy", .busy), ("Studying", .busy), ("At work", .busy), ("Studying", .busy),
        ("In a meeting", .busy), ("At the gym", .busy), ("At home", .free), ("With friends", .custom),
        ("Out and about", .custom), ("Cooking", .custom), ("On the tram", .custom), ("Driving", .busy),
    ]

    private var durations: [(String, Date?)] {
        let evening = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: .now)!
        return [("30 min", .now.addingTimeInterval(1800)), ("1 h", .now.addingTimeInterval(3600)),
                ("2 h", .now.addingTimeInterval(7200)), ("Until \(Overlap.hhmm(evening, model.me.timeZone))", evening), ("Not sure", nil)]
    }

    var body: some View {
        let partner = model.who.partner
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    label("I’m")
                    FlowLayout {
                        ForEach(Self.presets
                                + (ownWords.isEmpty ? [] : [(ownWords, .custom)]), id: \.0) { item in
                            pick(item.0, what == item.0) { what = item.0; kind = item.1 }
                        }
                        Button { draft = ""; writing = true } label: { Label("Own words", systemImage: "pencil").chip() }
                    }
                    label("For about").padding(.top, 24)
                    FlowLayout {
                        ForEach(durations.indices, id: \.self) { i in pick(durations[i].0, length == i) { length = i } }
                    }
                    if durations[length].1 != nil {
                        label("Then").padding(.top, 24)
                        Picker("Then", selection: $then) {
                            ForEach(["Busy", "Clear", "Ask me"], id: \.self) { Text($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    Text(preview(partner)).font(.subheadline).foregroundColor(.usInk2).padding(.top, 24)
                }
                .padding(20).padding(.bottom, 24)
            }
            .background(Color.usBg.ignoresSafeArea())
            .navigationTitle("Your status")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.foregroundColor(.usTint) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") {
                        model.setStatus(Status(kind: kind, text: what, until: durations[length].1, then: then))
                        dismiss()
                    }
                    .fontWeight(.semibold).foregroundColor(.usTint)
                }
            }
            .sheet(isPresented: $writing) { ownWordsSheet }
        }
        .onAppear {
            if let s = model.me.status { what = s.text; kind = s.kind }
            if let pending = UserDefaults.standard.string(forKey: "pendingStatus") {   // tapped from the iOS 16 widget
                what = pending; kind = pending == "Busy" ? .busy : pending == "Free" ? .free : .custom
                UserDefaults.standard.removeObject(forKey: "pendingStatus")
            }
        }
    }

    // S2: own words
    private var ownWordsSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    TextField("", text: $draft).font(.title2).onChange(of: draft) { draft = String($0.prefix(30)) }
                    Text("\(draft.count)/30").font(.footnote).foregroundColor(.usInk3)
                }
                .padding(.bottom, 10).overlay(alignment: .bottom) { Color.usTint.frame(height: 2) }
                label("Counts as").padding(.top, 24)
                HStack { pick("Free", kind == .free) { kind = .free }; pick("Busy", kind != .free) { kind = .busy } }
                label("For about").padding(.top, 24)
                FlowLayout { ForEach(durations.indices.dropFirst(), id: \.self) { i in pick(durations[i].0, length == i) { length = i } } }
                Text("Saved to your widget for next time. “Not sure” stays until you change it, and never past your sleep window.")
                    .font(.footnote).foregroundColor(.usInk2).padding(.top, 24)
                Spacer()
            }
            .padding(20)
            .background(Color.usBg.ignoresSafeArea())
            .navigationTitle("Your words")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { writing = false }.foregroundColor(.usTint) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") {
                        ownWords = draft; what = draft
                        if kind == .free { kind = .free } else { kind = .busy }
                        writing = false
                    }
                    .fontWeight(.semibold).foregroundColor(.usTint).disabled(draft.isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func preview(_ partner: Person) -> String {
        guard let until = durations[length].1 else { return "\(partner.name) sees \(what)" }
        let after = then == "Clear" ? "" : then == "Busy" ? ", then busy" : ", then a nudge to update"
        return "\(partner.name) sees \(what) until \(Overlap.hhmm(until, model.me.timeZone))\(after)"
    }

    private func label(_ t: String) -> some View {
        Text(t.uppercased()).font(.footnote.weight(.semibold)).foregroundColor(.usInk2).padding(.bottom, 8)
    }

    private func pick(_ t: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.subheadline.weight(on ? .semibold : .medium))
                .foregroundColor(on ? .usOnTint : .usInk)
                .padding(.horizontal, 16).frame(height: 40)
                .background(on ? Color.usTint : Color.usFill, in: Capsule())
        }
    }
}

// MARK: G3 Shared map

struct SharedMapScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var noFaceTime = false
    @State private var region = MKCoordinateRegion(center: .init(latitude: 51.507, longitude: -0.128), latitudinalMeters: 3000, longitudinalMeters: 3000)
    @State private var area = ""

    private struct Dot: Identifiable { let id: Person; let coord: CLLocationCoordinate2D }

    private var dots: [Dot] {
        [(model.who, model.me), (model.who.partner, model.partner)].compactMap { who, state in
            guard state.isSharing, let c = state.location else { return nil }
            return Dot(id: who, coord: .init(latitude: c.lat, longitude: c.lon))
        }
    }

    var body: some View {
        let partner = model.who.partner
        ZStack(alignment: .top) {
            Map(coordinateRegion: $region, showsUserLocation: true, annotationItems: dots) { d in
                MapAnnotation(coordinate: d.coord) {
                    Circle().fill(d.id.color).frame(width: 18, height: 18).overlay(Circle().stroke(.white, lineWidth: 3))
                        .background(Circle().fill(d.id.color.opacity(0.25)).frame(width: 60, height: 60))
                }
            }
            .ignoresSafeArea()

            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundColor(.usInk)
                        .frame(width: 40, height: 40).background(Color.usSurface, in: Circle())
                }
            }
            .padding(20)

            VStack(spacing: 10) {
                Spacer()
                VStack(alignment: .leading, spacing: 6) {
                    if model.partner.isSharing {
                        Text("\(partner.name)\(area.isEmpty ? "" : " · near \(area)")").font(.title3.weight(.semibold))
                        Text("Updated just now · sharing until \(Overlap.hhmm(model.partner.sharingUntil!, model.me.timeZone))")
                            .font(.subheadline).foregroundColor(.usInk2)
                    } else {
                        Text("\(partner.name) · not sharing").font(.title3.weight(.semibold))
                    }
                    HStack(spacing: 10) {
                        Button { noFaceTime = !model.callPartner() } label: { Label("FaceTime", systemImage: "video").frame(maxWidth: .infinity) }
                            .buttonStyle(.bordered)
                        Button { model.sendHeart() } label: { Label("Send ❤️", systemImage: "heart.fill").frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent)
                    }
                    .tint(.usTint).padding(.top, 8)
                }
                .padding(20)
                .background(Color.usSurface, in: RoundedRectangle(cornerRadius: Radius.widget, style: .continuous))
                if model.me.isSharing {
                    HStack {
                        Circle().fill(model.who.color).frame(width: 8, height: 8)
                        Text("You’re sharing until \(Overlap.hhmm(model.me.sharingUntil!, model.me.timeZone)) · ")
                        + Text("Stop").foregroundColor(.usTint).fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .onTapGesture { model.stopSharing() }
                    .padding(.horizontal, 14).frame(height: 36).background(Color.usSurface, in: Capsule())
                }
            }
            .padding(16)
        }
        .foregroundColor(.usInk)
        .alert("Can’t call yet", isPresented: $noFaceTime) { Button("OK", role: .cancel) {} } message: { Text(model.noFaceTimeText) }
        .task {
            if let d = dots.first(where: { $0.id == partner }) ?? dots.first {
                region.center = d.coord
                if let place = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: d.coord.latitude, longitude: d.coord.longitude)).first {
                    area = place.name ?? place.subLocality ?? ""
                }
            }
        }
    }
}

// MARK: The partner's shared trip

private struct PartnerDot: Identifiable { let id = 0; let coord: CLLocationCoordinate2D }

struct PartnerTripSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let openMap: () -> Void

    var body: some View {
        let partner = model.who.partner
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let trip = model.partner.trip {
                    HStack { LineBadge(line: trip.line, mode: nil); Text("to \(trip.destination)").font(.title3.weight(.semibold)) }
                    Text("\(partner.name) arrives").foregroundColor(.usInk2).padding(.top, 12)
                    Text(Overlap.hhmm(trip.arrival, model.me.timeZone)).font(.rideHero).monospacedDigit()
                    Text(trip.arrival, style: .relative).font(.title3).foregroundColor(.usInk2)
                    if let lat = trip.lat, let lon = trip.lon {
                        let dot = [PartnerDot(coord: .init(latitude: lat, longitude: lon))]
                        Map(coordinateRegion: .constant(MKCoordinateRegion(center: dot[0].coord, latitudinalMeters: 2000, longitudinalMeters: 2000)),
                            annotationItems: dot) { d in
                            MapAnnotation(coordinate: d.coord) {
                                Circle().fill(partner.color).frame(width: 16, height: 16).overlay(Circle().stroke(.white, lineWidth: 3))
                            }
                        }
                        .frame(height: 180).clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        Text("From \(partner.name)’s phone GPS. Arrival is estimated from how fast \(partner.they) \(partner.verb("is", "are")) getting closer.")
                            .font(.caption).foregroundColor(.usInk2)
                    }
                    if model.partner.isSharing {
                        PrimaryButton("See \(partner.them) on the map") { dismiss(); openMap() }.padding(.top, 20)
                    }
                    Text("\(partner.name) chose to share this trip. It disappears when the trip ends.").font(.footnote).foregroundColor(.usInk2).padding(.top, 8)
                } else {
                    Text("Trip ended.").font(.title3)
                }
                Spacer()
            }
            .padding(24)
            .foregroundColor(.usInk)
            .background(Color.usBg.ignoresSafeArea())
            .toolbar { Button("Done") { dismiss() }.foregroundColor(.usTint) }
        }
        .presentationDetents([.medium, .large])
    }
}
