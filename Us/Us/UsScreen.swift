import SwiftUI

/// Us tab (A1, G1, G2, G2b, N1, N2, L1, L2).
struct UsScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var sheet: Sheet?
    @State private var showSettings = false
    @AppStorage("gotHome") private var gotHomeMode = "undecided"
    @AppStorage("answeredAsk") private var answeredAsk = 0.0

    enum Sheet: Identifiable { case ask, status, map, snap, partnerTrip, together, share, checkIn, hold; var id: Self { self } }

    @AppStorage("pairId") private var pairId: String?   // set by FirebaseSync the moment the other phone joins
    @AppStorage("myCode") private var myCode = ""
    private var me: Person { model.who }
    private var partner: Person { me.partner }
    private var p: PersonState { model.partner }

    /// Visit mode: both phones in one city.
    private var together: Bool { !model.me.city.isEmpty && model.me.city == p.city && model.me.timeZone == p.timeZone }
    private var justUp: Bool { (p.upAt ?? .distantPast) > .now.addingTimeInterval(-2 * 3600) }
    private var receivedTap: Tap? { p.tap.flatMap { $0.at > .now.addingTimeInterval(-3600) ? $0 : nil } }

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { _ in
                VStack(spacing: 0) {
                ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Text("Us").font(.system(size: 30, design: .serif)).tracking(-0.5)
                        Spacer()
                        Button { showSettings = true } label: {
                            Image(systemName: "gearshape").font(.system(size: 21)).foregroundColor(.usInk2).frame(width: 40, height: 40)
                        }
                        .accessibilityLabel("Settings")
                        .padding(.trailing, -8)
                    }
                    .padding(.top, 8)
                    if Sync.isConfigured && pairId == nil && !myCode.isEmpty { waitingCard }

                    if together {
                        VisitView()
                    } else {
                        hero
                        locationCard
                        card {
                            selfLine
                            checkInLine
                        }
                        if overlap != nil || model.onThisDay != nil { card { todayLines } }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Send a little tap").font(.footnote.weight(.semibold)).foregroundColor(.usInk2)
                            chips
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
                }
                // Heart and quick actions stay pinned under the scrolling content.
                VStack(spacing: 0) {
                    if let t = model.toast { toastView(t).frame(maxWidth: .infinity).padding(.bottom, 14) }
                    actions.padding(.horizontal, 24).padding(.vertical, 14)
                }
                .frame(maxWidth: .infinity)
                .background(Color.usBg.shadow(color: .black.opacity(0.12), radius: 8, y: -4))
                }
            }
            .foregroundColor(.usInk)
            .background(alignment: .top) {
                LinearGradient(colors: [Color(light: 0xF6DCD8, dark: 0x2C1618), .usBg], startPoint: .top, endPoint: .bottom)
                    .frame(height: 460).ignoresSafeArea()
            }
            .background(Color.usBg.ignoresSafeArea())
            .navigationDestination(isPresented: $showSettings) { SettingsScreen() }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .ask: AskReceivedSheet { answeredAsk = Date.now.timeIntervalSince1970 }
            case .status: StatusSheet()
            case .map: SharedMapScreen()
            case .snap: SnapCamera()
            case .partnerTrip: PartnerTripSheet { sheet = .map }
            case .together: TogetherSheet()
            case .share: StartSharingSheet().presentationDetents([.medium, .large])
            case .checkIn: CheckInSheet()
            case .hold: NavigationStack { HoldScreen() }
            }
        }
        .onOpenURL { url in   // from widgets: us://snap, us://status?text=Busy&minutes=60
            if url.host == "snap" { sheet = .snap }
            if url.host == "tap" { Task { await WidgetActions.thinking() } }   // widget tap that opened Us (iOS 16, or if iOS didn't run the button)
            if url.host == "status" {
                let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                if let t = q.first(where: { $0.name == "text" })?.value, !t.isEmpty { UserDefaults.standard.set(t, forKey: "pendingStatus") }
                sheet = .status
            }
        }
        .onAppear {
            if let asked = p.askedAt, asked > .now.addingTimeInterval(-3600), asked.timeIntervalSince1970 > answeredAsk { sheet = .ask }
        }
    }

    // MARK: Partner hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) { Circle().fill(partner.color).frame(width: 10, height: 10); Text(partner.name) }
                .font(.body.weight(.semibold))
            Text(Overlap.hhmm(.now, p.timeZone)).font(.heroTime).tracking(-4).monospacedDigit()
                .foregroundColor(.usInk).padding(.top, 6).padding(.leading, -4)
            if justUp {
                Label("Lumos, \(partner.name)’s up · \(ago(p.upAt!))", systemImage: "sun.max")
                    .font(.system(size: 19)).foregroundColor(.usInk2).padding(.top, 8)
            } else {
                (Text([p.city, p.tempC.map { "\($0)°" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                 + Text(p.status == nil ? "" : " · ")
                 + Text(p.status?.text ?? "").foregroundColor(partner.ink).fontWeight(.semibold))
                    .font(.system(size: 19)).foregroundColor(.usInk2).padding(.top, 8)
                if let trip = p.trip, trip.arrival > .now {
                    Button { sheet = .partnerTrip } label: {
                        (Text("On the \(trip.line) to \(trip.destination) · arrives \(Overlap.hhmm(trip.arrival, model.me.timeZone)) · ")
                         + Text("Trip").foregroundColor(.usTint).fontWeight(.semibold))
                    }
                    .font(.subheadline).foregroundColor(.usInk).padding(.top, 14)
                }
                if let tap = receivedTap {
                    Text(Self.tapLine(tap.text) + " · " + ago(tap.at)).font(.feeling.italic()).padding(.top, 14)
                }
            }
        }
    }

    static func tapLine(_ text: String) -> String {
        text.hasPrefix("Nox") || text.hasPrefix("Call") || text.hasPrefix("Box") ? "says “\(text)”" : "is \(text.lowercased())"
    }

    // MARK: Location card: theirs, mine, and the map

    private var locationCard: some View {
        card {
            HStack {
                Label("Location", systemImage: "location.fill").font(.subheadline.weight(.semibold))
                Spacer()
                Button { sheet = .map } label: { Text("Open map").font(.subheadline.weight(.semibold)).foregroundColor(.usTint) }
            }
            HStack {
                if p.paused {
                    Text("\(partner.name) paused sharing").foregroundColor(.usInk2)
                } else if p.isSharing {
                    Text("\(partner.name) is sharing until \(Overlap.hhmm(p.sharingUntil!, model.me.timeZone))").foregroundColor(.usInk2)
                } else {
                    Text("\(partner.name) isn’t sharing").foregroundColor(.usInk2)
                    Spacer()
                    Button("Ask") { model.askToShare(); model.show("Asked. Nothing changes unless \(partner.they) \(partner.verb("says", "say")) yes.") }
                        .fontWeight(.semibold).foregroundColor(.usTint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Hairline()
            HStack {
                if model.me.paused {
                    Text("Your sharing is paused").foregroundColor(.usInk2)
                    Spacer()
                    Button("Resume") { model.setPaused(false) }.fontWeight(.semibold).foregroundColor(.usTint)
                } else if model.me.isSharing {
                    Text("You’re sharing until \(Overlap.hhmm(model.me.sharingUntil!, model.me.timeZone))").foregroundColor(.usInk2)
                    Spacer()
                    Button("Stop") { model.stopSharing() }.fontWeight(.semibold).foregroundColor(.usCancel).accessibilityLabel("Stop sharing")
                } else {
                    Text("You’re not sharing").foregroundColor(.usInk2)
                    Spacer()
                    Button("Share mine") { sheet = .share }.fontWeight(.semibold).foregroundColor(.usTint).accessibilityLabel("Share my location")
                }
            }
        }
        .font(.subheadline)
    }


    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.usSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: You line, on this day, overlap

    private var selfLine: some View {
        Button { sheet = .status } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Circle().fill(me.color).frame(width: 8, height: 8)
                    Text("You · \(Overlap.hhmm(.now, model.me.timeZone)) \(model.me.city)")
                }
                .font(.subheadline).foregroundColor(.usInk2)
                // Your status, big: it's what the other phone sees.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(model.me.status?.text ?? "Set your status").font(.title3.weight(.bold))
                        .foregroundColor(model.me.status == nil ? .usTint : me.ink)
                    if let until = model.me.status?.until {
                        Text("until \(Overlap.hhmm(until, model.me.timeZone))").font(.subheadline).foregroundColor(.usInk2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(.usInk3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var overlap: (start: Date, end: Date)? {
        Overlap.next(me: model.me, partner: p, events: model.calendarEvents)
    }

    private var checkInLine: some View {
            Button { sheet = .checkIn } label: {
                if let c = p.checkIns.last, Calendar.current.isDateInToday(c.at) {
                    (Text("\(partner.name) feels ") + Text(c.line).foregroundColor(partner.ink).fontWeight(.semibold)).font(.subheadline)
                } else if let c = model.me.checkIns.last, Calendar.current.isDateInToday(c.at) {
                    (Text("You checked in: ") + Text(c.feeling).fontWeight(.semibold)).font(.subheadline)
                } else {
                    (Text("How are you, really? ") + Text("Check in").foregroundColor(.usTint).fontWeight(.semibold)).font(.subheadline)
                }
            }
            .foregroundColor(.usInk2)
    }

    @ViewBuilder private var todayLines: some View {
            if let m = model.onThisDay {
                Button { sheet = .together } label: {
                    Text("On this day in \(String(Calendar.current.component(.year, from: m.date))): \(m.note.isEmpty ? "a photo" : m.note)")
                        .font(.subheadline.italic()).foregroundColor(.usInk2).lineLimit(1)
                }
            }
            if let o = overlap {
                let partnerA = me == .partnerA ? model.me.timeZone : p.timeZone
                let partnerB = me == .partnerB ? model.me.timeZone : p.timeZone
                let mine = model.me.timeZone, theirs = p.timeZone
                let theirTimes = mine == theirs ? "" : " · \(partner.name)’s \(Overlap.hhmm(o.start, theirs))–\(Overlap.hhmm(o.end, theirs))"
                Label("Both free \(Calendar.current.isDateInToday(o.start) ? "today" : "tomorrow") \(Overlap.hhmm(o.start, mine))–\(Overlap.hhmm(o.end, mine))\(theirTimes)", systemImage: "clock")
                    .font(.subheadline).foregroundColor(.usInk2)
            }
    }

    /// Until the other person enters the code: show it again, and keep it alive (codes last 24 h).
    private var waitingCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Waiting for \(partner.name) to pair").font(.subheadline.weight(.semibold))
                Text("Your code: \(myCode.prefix(3)) \(myCode.dropFirst(3))").font(.subheadline.monospaced()).foregroundColor(.usInk2)
            }
            Spacer()
            ShareLink(item: "\(myCode.prefix(3)) \(myCode.dropFirst(3))") { Label("Share", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold)) }
                .foregroundColor(.usTint)
        }
        .padding(14)
        .background(Color.usSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onAppear { if !myCode.isEmpty { (Sync.shared.backend as? FirebaseSync)?.createCode(myCode, me: Person.me) } }
    }

    // MARK: Taps

    private var chipTexts: [String] {
        if justUp { return ["Good morning", "Missing you", "Thinking of you"] }
        var t = model.taps
        if let r = receivedTap, let i = t.firstIndex(of: r.text) { t[i] = r.text + " too"; t.swapAt(0, i) }
        if gotHomeMode == "manual" { t.insert("I’m home 🏠", at: 0) }
        return t
    }

    private var chips: some View {
        FlowLayout(spacing: 8) {
            ForEach(chipTexts, id: \.self) { text in
                let sent = model.me.tap?.text == text && (model.me.tap?.at ?? .distantPast) > .now.addingTimeInterval(-30)
                Button {
                    text.hasPrefix("I’m home") ? model.gotHome(automatic: false) : model.sendTap(text)
                } label: {
                    HStack(spacing: 6) {
                        if sent { Image(systemName: "checkmark").font(.footnote.weight(.bold)) }
                        Text(text)
                    }
                    .chip()
                }
            }
            if let o = overlap, !justUp {
                let t = Overlap.hhmm(o.start, model.me.timeZone)
                let text = me == .partnerA ? "Box box? \(t)" : "Call at \(t)?"
                Button { model.sendTap(text) } label: {
                    Label(text, systemImage: "video").font(.subheadline.weight(.semibold))
                        .foregroundColor(me.ink).padding(.horizontal, 16).frame(height: 40)
                        .background(me.soft, in: Capsule())
                }
            }
        }
    }

    // MARK: Heart, camera, toast

    private var actions: some View {
        HStack(spacing: 10) {
            HeartButton { model.sendHeart() }
            Button { sheet = .snap } label: {
                Image(systemName: "camera").font(.system(size: 22)).foregroundColor(.usInk)
                    .frame(width: 52, height: 52).background(Color.usFill, in: Circle())
            }
            .accessibilityLabel("Snap")
            Button { sheet = .hold } label: {
                Image(systemName: "hand.point.up.left").font(.system(size: 22)).foregroundColor(.usInk)
                    .frame(width: 52, height: 52).background(Color.usFill, in: Circle())
            }
            .accessibilityLabel("Hold")
            let morning = (4..<15).contains(Calendar.current.component(.hour, from: .now))
            Button { morning ? model.sayGoodMorning() : model.sayGoodnight() } label: {
                Image(systemName: morning ? "sun.max" : "moon.zzz").font(.system(size: 22)).foregroundColor(.usInk)
                    .frame(width: 52, height: 52).background(Color.usFill, in: Circle())
            }
            .accessibilityLabel(morning ? "Good morning" : "Goodnight")
            .contextMenu {
                Button { model.sayGoodMorning() } label: { Label("Good morning ☀️", systemImage: "sun.max") }
                Button { model.sayGoodnight() } label: { Label("Goodnight 🌙", systemImage: "moon.zzz") }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func toastView(_ t: AppModel.Toast) -> some View {
        HStack(spacing: 6) {
            Text(t.text)
            if let undo = t.undo { Text("·"); Button("Undo", action: undo).foregroundColor(.usTint).fontWeight(.semibold) }
        }
        .font(.subheadline).foregroundColor(.usInk2)
    }

    private func ago(_ d: Date) -> String {
        let m = Int(Date.now.timeIntervalSince(d) / 60)
        return m < 2 ? "just now" : m < 60 ? "\(m) min ago" : "\(m / 60) h ago"
    }
}

// MARK: Shared pieces

struct HeartButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            let small = UIScreen.main.bounds.height < 700   // iPhone SE: leave room for the cards
            Image(systemName: "heart.fill").font(.system(size: small ? 30 : 38)).foregroundColor(.white)
                .frame(width: small ? 68 : 88, height: small ? 68 : 88)
                .background(LinearGradient(colors: [Color(light: 0xE3262E, dark: 0xE3262E), Color(light: 0xA50F18, dark: 0xA50F18)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                .shadow(color: Color(light: 0xA50F18, dark: 0xA50F18).opacity(0.5), radius: 15, y: 14)
        }
        .accessibilityLabel("Send a heart")
    }
}

/// SharingPill(state: .sharing(until:) | .paused | .off). Off shows nothing for yourself.
struct SharingPill: View {
    enum State { case sharing(Date), paused, off }
    let state: State
    let partner: Person
    let action: () -> Void

    var body: some View {
        switch state {
        case .off: EmptyView()
        case .paused:
            HStack(spacing: 8) {
                Image(systemName: "pause.fill").font(.system(size: 11)).foregroundColor(.usInk2)
                Text("Sharing paused")
                Button("Resume", action: action).font(.subheadline.weight(.semibold)).foregroundColor(.usTint)
                    .padding(.horizontal, 10).frame(height: 26).background(Color.usSurface, in: Capsule())
            }
            .font(.system(size: 14, weight: .medium)).padding(.leading, 12).padding(.trailing, 6).frame(height: 36)
            .background(Color.usFill, in: Capsule()).padding(.leading, -8)
        case .sharing(let until):
            HStack(spacing: 8) {
                Circle().fill(partner.partner.color).frame(width: 8, height: 8)
                Text("Sharing your location with \(partner.name) until \(Overlap.hhmm(until, TimeZone.current.identifier))")
                    .lineLimit(1).minimumScaleFactor(0.8)
                Button("Stop", action: action).font(.subheadline.weight(.semibold)).foregroundColor(.usTint)
                    .padding(.horizontal, 10).frame(height: 26).background(Color.usSurface, in: Capsule())
            }
            .font(.system(size: 14, weight: .medium)).padding(.leading, 12).padding(.trailing, 6).frame(height: 36)
            .background(partner.partner.soft, in: Capsule()).padding(.leading, -8)
        }
    }
}

extension View {
    /// 40 pt quiet chip.
    func chip(selected: Bool = false) -> some View {
        font(.subheadline.weight(.medium)).foregroundColor(.usInk)
            .padding(.horizontal, 16).frame(height: 40).background(selected ? Color.usTint.opacity(0.18) : .usFill, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.usTint : .clear, lineWidth: 2))
    }
}

/// Wrapping row of chips (iOS 16 Layout).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: .unspecified)
                x += s.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ maxWidth: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows = [Row()]
        for i in subviews.indices {
            let s = subviews[i].sizeThatFits(.unspecified)
            if rows[rows.count - 1].width + s.width > maxWidth, !rows[rows.count - 1].items.isEmpty {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + spacing))
            }
            rows[rows.count - 1].items.append(i)
            rows[rows.count - 1].width += s.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, s.height)
        }
        return rows
    }
}
