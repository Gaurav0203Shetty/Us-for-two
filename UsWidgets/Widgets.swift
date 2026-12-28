import WidgetKit
import SwiftUI
import ActivityKit
import AppIntents

@main
struct UsWidgets: WidgetBundle {
    var body: some Widget {
        PartnerWidget()
        StatusWidget()
        SnapWidget()
        CalendarWidget()
        RideHomeWidget()
        PetWidget()
        ThinkingWidget()
        if #available(iOS 16.1, *) { RideLiveActivity() }
        if #available(iOS 18, *) { BusyControl(); FreeControl() }
    }
}

/// Everything a widget shows, read from the app group.
struct Snapshot: TimelineEntry {
    let date: Date
    let me: PersonState
    let partner: PersonState
    let pair: PairState
    let events: [Event]
    var departures: [Transit.Departure] = []
    var home: WidgetHome?

    static func load(_ date: Date = .now) -> Snapshot {
        Snapshot(date: date, me: Store.load("me") ?? .init(), partner: Store.load("partner") ?? .init(),
                 pair: Store.load("pair") ?? .init(), events: Store.load("events") ?? [], home: Store.load("widgetHome"))
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Snapshot { .load() }
    func getSnapshot(in context: Context, completion: @escaping (Snapshot) -> Void) { completion(.load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Snapshot>) -> Void) {
        // One entry a minute for the next 30 min so clocks and countdowns stay right.
        var dates = (0..<30).map { Date.now.addingTimeInterval(Double($0) * 60) }
        // Thinking of you: one more entry when its "Sent" runs out, so it turns back into the heart on time.
        if let reset = ThinkingSent.resetAt(now: .now, sentAt: Store.defaults.object(forKey: "widgetTapAt") as? Date) { dates.append(reset) }
        dates.sort()
        completion(Timeline(entries: dates.map { Snapshot.load($0) }, policy: .atEnd))
    }
}

private let me = Person.me
private var partner: Person { me.partner }

private func statusLine(_ p: PersonState) -> String {
    guard let st = p.status else { return "" }
    return st.until.map { "\(st.text) · until \(Overlap.hhmm($0, TimeZone.current.identifier))" } ?? st.text
}

// MARK: Partner (G6 "PartnerA 17:00 Busy until 18:00", G7 lock screen)

struct PartnerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "partner", provider: Provider()) { s in
            PartnerView(s: s).widgetBackground()
        }
        .configurationDisplayName(partner.name)
        .description("\(partner.name)’s time and status." as String)   // plain String: WidgetKit rejects formatted text here
        .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryInline])
    }
}

struct PartnerView: View {
    let s: Snapshot
    @Environment(\.widgetFamily) var family

    var body: some View {
        let time = Overlap.hhmm(s.date, s.partner.timeZone)
        switch family {
        case .accessoryInline:
            Text("\(partner.name) · \(time)")
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text("\(partner.name) · \(time)").font(.headline)
                if let trip = s.partner.trip {
                    Text("On the \(trip.line)")
                    Text("Home \(Overlap.hhmm(trip.arrival, TimeZone.current.identifier))")
                } else {
                    Text(statusLine(s.partner))
                }
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) { Circle().fill(partner.color).frame(width: 8, height: 8); Text(partner.name).font(.subheadline.weight(.semibold)) }
                Text(time).font(.system(size: 44, weight: .light)).monospacedDigit()
                Text(statusLine(s.partner)).font(.footnote.weight(.semibold)).foregroundColor(partner.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: Snap (A21b, G6)

struct SnapWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "snap", provider: Provider()) { s in
            SnapCard(snap: s.partner.snap, image: s.partner.snap.flatMap { UIImage(contentsOfFile: SnapFiles.url($0.imageFile).path) }, name: partner.name)
                .widgetURL(URL(string: "us://snap"))
                .fullBleedWidget()
        }
        .configurationDisplayName("Snap")
        .description("\(partner.name)’s latest snap. Tap to send yours." as String)
        .supportedFamilies([.systemSmall])   // square, like the camera frame: the whole photo shows
    }
}

// MARK: Status (S3)

struct SetStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Set status"
    @Parameter(title: "Text") var text: String
    @Parameter(title: "Minutes, 0 = not sure") var minutes: Int

    init() {}
    init(text: String, minutes: Int) { self.text = text; self.minutes = minutes }

    @MainActor func perform() async throws -> some IntentResult {
        var mine: PersonState = Store.load("me") ?? .init()
        let current = mine.status
        let words = text.isEmpty ? (current?.text ?? "Free") : text
        mine.status = Status(kind: words == "Free" ? .free : words == "Busy" ? .busy : .custom, text: words,
                             until: minutes > 0 ? .now.addingTimeInterval(Double(minutes) * 60) : nil)
        Store.save(mine, "me")
        Store.defaults.set(true, forKey: "statusFromWidget")   // the app pushes it on next launch
        return .result()
    }
}

struct StatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "status", provider: Provider()) { s in StatusView(s: s).widgetBackground() }
            .configurationDisplayName("Status")
            .description("Set your status in one tap.")
            .supportedFamilies([.systemMedium])
    }
}

struct StatusView: View {
    let s: Snapshot

    var body: some View {
        let own = Store.defaults.string(forKey: "ownWords") ?? ""
        VStack(alignment: .leading, spacing: 5) {
            // Theirs big (what you glance at the widget for), yours small underneath; the buttons set yours.
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(s.partner.status?.text ?? "No status").font(.title3.weight(.bold)).foregroundColor(s.partner.status == nil ? .usInk2 : partner.ink)
                if let until = s.partner.status?.until {
                    Text("until \(Overlap.hhmm(until, TimeZone.current.identifier))").font(.caption).foregroundColor(.usInk2)
                }
                Spacer(minLength: 0)
                Text(partner.name).font(.caption2.weight(.semibold)).foregroundColor(.usInk3)
            }
            .lineLimit(1)
            (Text("You: ").foregroundColor(.usInk2)
             + Text(statusLine(s.me).isEmpty ? "no status" : statusLine(s.me)).fontWeight(.semibold).foregroundColor(me.ink))
                .font(.caption).lineLimit(1)
            Spacer(minLength: 2)
            HStack(spacing: 5) {
                tile("Free", minutes: -1, on: s.me.status?.text == "Free")
                tile("Busy", minutes: -1, on: s.me.status?.text == "Busy")
                if !own.isEmpty { tile(own, minutes: -1, on: s.me.status?.text == own) }
                Link(destination: URL(string: "us://status")!) { Image(systemName: "pencil").font(.caption).frame(width: 28, height: 26).background(Color.usFill, in: Capsule()) }
            }
            HStack(spacing: 5) {
                tile("30m", minutes: 30, on: false)
                tile("1 h", minutes: 60, on: false)
                tile("2 h", minutes: 120, on: false)
                tile("Not sure", minutes: 0, on: false)
            }
        }
        .foregroundColor(.usInk)
    }

    /// iOS 17+: updates in place. iOS 16: opens Us with the choice filled in.
    @ViewBuilder private func tile(_ label: String, minutes: Int, on: Bool) -> some View {
        let text = minutes < 0 ? label : ""
        let mins = max(0, minutes < 0 ? 60 : minutes)
        let look = Text(label).font(.caption2.weight(.semibold)).lineLimit(1).padding(.horizontal, 8).frame(height: 26)
            .frame(maxWidth: .infinity).foregroundColor(on ? .usOnTint : .usInk).background(on ? Color.usTint : Color.usFill, in: Capsule())
        if #available(iOS 17, *) {
            Button(intent: SetStatusIntent(text: text, minutes: mins)) { look }.buttonStyle(.plain)
        } else {
            Link(destination: URL(string: "us://status?text=\(text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")&minutes=\(mins)")!) { look }
        }
    }
}

// MARK: Calendar (A21b, G6)

struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "calendar", provider: Provider()) { s in
            let zone = TimeZone.current.identifier
            let today = s.events.filter { Calendar.current.isDateInToday($0.start) && $0.end > s.date }.sorted { $0.start < $1.start }.prefix(3)
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("Calendar").font(.subheadline.weight(.semibold)); Spacer(); Text(s.date.formatted(.dateTime.weekday().day())).font(.caption).foregroundColor(.usInk2) }
                ForEach(Array(today)) { e in
                    HStack(spacing: 6) {
                        Capsule().fill(e.shared ? AnyShapeStyle(LinearGradient(colors: [.partnerA, .partnerB], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(e.owner.color))
                            .frame(width: 3, height: 16)
                        Text(Overlap.hhmm(e.start, zone)).font(.caption.monospacedDigit()).foregroundColor(.usInk2)
                        Text(e.title).font(.caption.weight(.semibold)).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let o = Overlap.next(me: s.me, partner: s.partner, events: s.events, from: s.date) {
                    Text("Free together \(Overlap.hhmm(o.start, zone))–\(Overlap.hhmm(o.end, zone))").font(.caption.weight(.semibold)).foregroundColor(.usLive)
                }
            }
            .foregroundColor(.usInk)
            .widgetBackground()
        }
        .configurationDisplayName("Calendar")
        .description("Today, both of you.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: Pet: drawn the same as in the app; its numbers keep drifting through the timeline

struct PetEntry: TimelineEntry {
    let date: Date
    let pets: [Pet]
    let note: String?
    var happy = false                // just fed or cuddled from the widget: a little cheer
    var pet: Pet? { pets.first { PetRules.needsCare($0) } ?? pets.first }   // the one to show when there's room for one

    /// Widgets can't animate continuously, so the pet strolls between spots: a new one every few minutes,
    /// and iOS 17 glides it over. Same date, same spot, so a reload doesn't make it jump.
    var spot: (x: CGFloat, facing: Int, pose: PixelPet.Pose) {
        func at(_ n: Int) -> CGFloat { CGFloat((UInt64(truncatingIfNeeded: n) &* 2654435761) % 1000) / 1000 }
        let n = Int(date.timeIntervalSince1970 / PetProvider.step), x = at(n) * 2 - 1, before = at(n - 1) * 2 - 1
        return (x, x < before ? -1 : 1, n % 4 == 0 ? .walk : .idle)
    }
}

struct PetProvider: TimelineProvider {
    private func entry(_ d: Date) -> PetEntry {
        let at = Store.defaults.object(forKey: "petWidgetNoteAt") as? Date
        let note = at.flatMap { $0 > d.addingTimeInterval(-300) ? Store.defaults.string(forKey: "petWidgetNote") : nil }
        return PetEntry(date: d, pets: ((Store.load("pets") as [Pet]?) ?? []).map { PetRules.advance($0, to: d) }, note: note,
                        happy: at.map { d >= $0.addingTimeInterval(-1) && d < $0.addingTimeInterval(Self.cheer) } ?? false)
    }
    static let step: TimeInterval = 180, cheer: TimeInterval = 20
    func placeholder(in context: Context) -> PetEntry { PetEntry(date: .now, pets: [Pet(name: "Mochi", species: .cat, colour: 1)], note: nil) }
    func getSnapshot(in context: Context, completion: @escaping (PetEntry) -> Void) {
        completion(context.isPreview && ((Store.load("pets") as [Pet]?) ?? []).isEmpty ? placeholder(in: context) : entry(.now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PetEntry>) -> Void) {
        // A step every 3 min for 3 h (entries are free; only reloads are budgeted), plus the end of a cheer.
        let now = Date.now, first = (now.timeIntervalSince1970 / Self.step).rounded(.up) * Self.step
        var dates = [now] + (0..<60).map { Date(timeIntervalSince1970: first + Double($0) * Self.step) }
        if let at = Store.defaults.object(forKey: "petWidgetNoteAt") as? Date, at.addingTimeInterval(Self.cheer) > now { dates.append(at.addingTimeInterval(Self.cheer + 0.1)) }
        completion(Timeline(entries: dates.sorted().map { entry($0) }, policy: .atEnd))
    }
}

struct PetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pet", provider: PetProvider()) { e in PetWidgetView(e: e).widgetURL(URL(string: "us://pet")) }
            .configurationDisplayName("Pet")
            .description("Your pet, how they’re doing, and a quick feed or cuddle.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct PetWidgetView: View {
    let e: PetEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if let p = e.pet {
            let mood = PetRules.mood(p)
            switch family {
            case .accessoryCircular:
                PetArt(p).padding(2).widgetBackground(padding: false)
            case .systemMedium:
                HStack(spacing: 12) {
                    VStack(spacing: 2) {
                        ZStack(alignment: .bottom) {
                            PixelScene(night: night(e.date, p), bed: false, bowl: false, nests: p.egg != nil ? [0.5] : [], pixel: 3)
                            walking(p, mood, size: 96, room: 12).padding(.bottom, 3 * CGFloat(PixelScene.groundRows - 1))
                        }
                        .frame(width: 120, height: 118).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text(e.note ?? PetRules.moodWord(mood)).font(.system(.caption2, design: .monospaced).weight(.bold)).foregroundColor(PetRules.needsCare(p) ? .usCancel : .usInk2).lineLimit(1)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(p.name).font(.system(.headline, design: .monospaced))
                            Spacer()
                            Text(p.egg != nil ? "EGG" : "LV \(PetRules.level(p.xp))").font(.system(.caption, design: .monospaced).weight(.heavy)).foregroundColor(.usInk2)
                        }
                        bar("🍖", p.food); bar("🎾", p.fun); bar("⚡️", p.energy); bar("🫧", p.clean)
                        if #available(iOS 17, *) {
                            HStack(spacing: 6) {
                                Button(intent: PetCareIntent("feed")) { pill("Feed") }.buttonStyle(.plain)
                                Button(intent: PetCareIntent("cuddle")) { pill("Cuddle") }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                .foregroundColor(.usInk)
                .widgetBackground()
            default:
                ZStack(alignment: .bottom) {
                    PixelScene(night: night(e.date, p), bed: false, bowl: false, nests: p.egg != nil ? [0.5] : [], pixel: 4)
                    VStack(spacing: 0) {
                        HStack {
                            Text(p.name).font(.system(size: 12, weight: .heavy, design: .monospaced))
                            Spacer()
                            Text(e.note ?? (p.egg != nil ? "🥚" : PetRules.moodWord(mood))).font(.system(size: 9, weight: .bold, design: .monospaced)).lineLimit(1)
                        }
                        .foregroundColor(.white).padding(.horizontal, 6).padding(.vertical, 3)
                        .background(PixelPet.hex(0x2A1E2C).opacity(0.7), in: RoundedRectangle(cornerRadius: 4))
                        .padding(.horizontal, 12)   // clear of the rounded corners
                        Spacer(minLength: 0)
                        walking(p, mood, size: 100, room: 30).padding(.bottom, 4 * CGFloat(PixelScene.groundRows - 1))
                    }
                    .padding(.top, 12)
                }
                .fullBleedWidget()
            }
        } else {
            VStack(spacing: 6) {
                PetArt(species: .cat, colour: 1, stage: .baby, mood: .content).frame(width: 64, height: 64)
                Text("Adopt a pet in Us").font(.system(.caption, design: .monospaced).weight(.bold)).multilineTextAlignment(.center)
            }
            .foregroundColor(.usInk2)
            .widgetBackground()
        }
    }

    /// Asleep and eggs stay put; otherwise they stand somewhere new each step, and cheer after a feed or cuddle.
    private func walking(_ p: Pet, _ mood: Pet.Mood, size: CGFloat, room: CGFloat) -> some View {
        let still = mood == .sleeping || p.egg != nil, s = e.spot
        return PetArt(p, pose: mood == .sleeping ? .sleep : e.happy ? .cheer : still ? .idle : s.pose,
                      frame: Int(e.date.timeIntervalSince1970 / PetProvider.step), facing: still ? 0 : s.facing)
            .frame(width: size, height: size)
            .offset(x: still ? 0 : s.x * room)
            .animation(.spring(response: 1.6, dampingFraction: 0.85), value: e.date)
    }

    private func night(_ d: Date, _ p: Pet) -> Bool {
        let h = Calendar.current.component(.hour, from: d)
        return h < 7 || h >= 20 || PetRules.mood(p) == .sleeping
    }

    private func bar(_ icon: String, _ v: Double) -> some View {
        HStack(spacing: 6) {
            Text(icon).font(.caption2)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.usFill)
                    Capsule().fill(v < 25 ? Color.usCancel : v < 50 ? Color.usDelay : Color.usLive).frame(width: max(5, g.size.width * v / 100))
                }
            }
            .frame(height: 7)
        }
    }

    private func pill(_ t: String) -> some View {
        Text(t).font(.caption2.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 24)
            .foregroundColor(.usOnTint).background(Color.usTint, in: Capsule())
    }
}

// MARK: Thinking of you: one tap from the home screen

struct ThinkingWidget: Widget {
    var body: some WidgetConfiguration {
        // The link is the fallback: if iOS opens Us rather than running the button, Us sends it on arrival.
        StaticConfiguration(kind: "thinking", provider: Provider()) { s in ThinkingView(s: s).widgetURL(URL(string: "us://tap")) }
            .configurationDisplayName("Thinking of you")
            .description("Let \(partner.name) know you’re thinking of them, without opening Us." as String)
            .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct ThinkingView: View {
    let s: Snapshot
    @Environment(\.widgetFamily) var family

    var body: some View {
        let sent = ThinkingSent.shows(at: s.date, sentAt: Store.defaults.object(forKey: "widgetTapAt") as? Date)
        let theirs = s.partner.tap.flatMap { $0.at > s.date.addingTimeInterval(-3600) ? $0 : nil }
        if family == .accessoryCircular {
            button {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: sent ? "checkmark" : "heart").font(.title2.weight(sent ? .bold : .regular))
                }
            }
            .widgetBackground(padding: false)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(partner.name).font(.subheadline.weight(.semibold)).foregroundColor(partner.ink).lineLimit(1)
                if let theirs { Text("\(theirs.text) · \(Overlap.hhmm(theirs.at, TimeZone.current.identifier))").font(.caption2).foregroundColor(.usInk2).lineLimit(2) }
                Spacer(minLength: 0)
                button { ThinkingFace(sent: sent) }
            }
            .foregroundColor(.usInk)
            .widgetBackground()
        }
    }

    /// iOS 17 sends in place; iOS 16 opens Us, which sends it.
    @ViewBuilder private func button<L: View>(@ViewBuilder _ label: () -> L) -> some View {
        if #available(iOS 17, *) {
            Button(intent: ThinkingOfYouIntent()) { label() }.buttonStyle(.plain)
        } else {
            Link(destination: URL(string: "us://tap")!) { label() }
        }
    }
}

// MARK: Ride home (A21b)

struct RideHomeProvider: TimelineProvider {
    func placeholder(in context: Context) -> Snapshot { .load() }
    func getSnapshot(in context: Context, completion: @escaping (Snapshot) -> Void) { completion(.load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Snapshot>) -> Void) {
        nonisolated(unsafe) let completion = completion   // WidgetKit calls this once; safe to hop
        Task {
            var s = Snapshot.load()
            if let home = s.home, let deps = try? await Transit.departures(home.stopId) {
                s.departures = Array(deps.filter { home.lines.isEmpty || home.lines.contains($0.line) }.filter { !$0.isCancelled }.prefix(2))
            }
            // ponytail: refresh every 5 min; a push-driven reload can replace this once the server watches trips.
            completion(Timeline(entries: [s], policy: .after(.now.addingTimeInterval(300))))
        }
    }
}

struct RideHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "rideHome", provider: RideHomeProvider()) { s in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Home from \(s.home?.stopName ?? "…")", systemImage: "house").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer()
                    if s.departures.contains(where: \.isLive) { Text("Live").font(.caption.weight(.semibold)).foregroundColor(.usLive) }
                }
                if s.home == nil { Text("Open Transit once to set this up.").font(.caption).foregroundColor(.usInk2) }
                ForEach(s.departures) { d in
                    HStack {
                        LineBadge(line: d.line, mode: d.group)
                        Text(d.headsign ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                        if d.place.delayMin > 0 { Text("+\(d.place.delayMin)").font(.caption.weight(.semibold)).foregroundColor(.usDelay) }
                        Spacer()
                        if let t = d.place.time { Text(t, style: .relative).font(.subheadline.weight(.bold)).monospacedDigit().multilineTextAlignment(.trailing) }
                    }
                }
            }
            .foregroundColor(.usInk)
            .widgetBackground()
        }
        .configurationDisplayName("Ride home")
        .description("Next departures home from your stop.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: Live Activity (A22, A25)

@available(iOS 16.1, *)
struct RideLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RideAttributes.self) { ctx in
            let s = ctx.state
            if let who = ctx.attributes.who {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(who) is on the \(s.line)").font(.headline)
                        Text("to \(ctx.attributes.destination) · arrives \(Overlap.hhmm(s.arrival, TimeZone.current.identifier))")
                            .font(.subheadline).foregroundColor(.usInk2)
                    }
                    Spacer()
                    Text(s.arrival, style: .timer).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit().multilineTextAlignment(.trailing)
                }
                .padding(16).foregroundColor(.usInk).activityBackgroundTint(Color.usBg)
            } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    LineBadge(line: s.line, mode: nil)
                    Text("to \(ctx.attributes.destination)").font(.headline)
                    Spacer()
                    Text("arr. \(Overlap.hhmm(s.arrival, TimeZone.current.identifier))").font(.subheadline).foregroundColor(.usInk2)
                }
                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading) {
                        Text("Your stop in").font(.caption).foregroundColor(.usInk2)
                        Text(s.stopsLeft <= 1 ? "next" : "\(s.stopsLeft) stops").font(.system(size: 34, weight: .bold, design: .rounded))
                    }
                    Spacer()
                    Text(s.arrival, style: .timer).font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit().multilineTextAlignment(.trailing)
                }
            }
            .padding(16)
            .foregroundColor(.usInk)
            .activityBackgroundTint(Color.usBg)
            }
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { LineBadge(line: s.line, mode: nil) }
                DynamicIslandExpandedRegion(.trailing) { Text(s.arrival, style: .timer).monospacedDigit().frame(width: 64) }
                DynamicIslandExpandedRegion(.center) { Text("to \(ctx.attributes.destination)").font(.headline).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 2) {
                        Text("Your stop in \(s.stopsLeft) stops").font(.title3.bold())
                        Text("Arrive \(Overlap.hhmm(s.arrival, TimeZone.current.identifier))").font(.caption).foregroundColor(.secondary)
                    }
                }
            } compactLeading: {
                Text(s.line).font(.caption.bold())
            } compactTrailing: {
                Text(s.arrival, style: .timer).monospacedDigit().frame(width: 44)
            } minimal: {
                Text("\(s.stopsLeft)").font(.caption.bold())
            }
        }
    }
}

// MARK: iOS 16/17 background helpers

extension View {
    @ViewBuilder func widgetBackground(padding: Bool = true) -> some View {
        if #available(iOS 17, *) {
            containerBackground(Color.usSurface, for: .widget)
        } else {
            (padding ? AnyView(self.padding()) : AnyView(self)).background(Color.usSurface)
        }
    }
}

// MARK: Control Center / lock screen controls (iOS 18)

@available(iOS 18, *)
struct BusyControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "status.busy") {
            ControlWidgetButton(action: SetStatusIntent(text: "Busy", minutes: 60)) { Label("Busy for 1 h", systemImage: "moon.zzz") }
        }
        .displayName("Busy for an hour")
    }
}

@available(iOS 18, *)
struct FreeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "status.free") {
            ControlWidgetButton(action: SetStatusIntent(text: "Free", minutes: 60)) { Label("Free", systemImage: "checkmark.circle") }
        }
        .displayName("Free to talk")
    }
}
