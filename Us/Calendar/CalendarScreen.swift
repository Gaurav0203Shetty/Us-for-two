import SwiftUI
import EventKit

/// A20 day side by side, G4 week, G5 add shared event, V1 visit mode.
struct CalendarScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var week = false
    @State private var adding = false
    @State private var requesting = false
    @State private var myTime = true

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    Picker("", selection: $week) { Text("Day").tag(false); Text("Week").tag(true) }
                        .pickerStyle(.segmented).frame(width: 160)
                    Spacer()
                    // Whose clock the week is drawn in: each phone's own time zone, learned from that phone.
                    if week && model.me.timeZone != model.partner.timeZone {
                        Picker("", selection: $myTime) {
                            Text("You").tag(true)
                            Text(model.partner.city.isEmpty ? model.who.partner.name : model.partner.city).tag(false)
                        }
                        .pickerStyle(.segmented).frame(width: 180)
                    }
                }
                .padding(.horizontal, 20)
                CallRequests()
                if week { WeekView(zone: zone(myTime ? model.who : model.who.partner)) } else { DayView() }
            }
            .foregroundColor(.usInk)
            .background(Color.usBg.ignoresSafeArea())
            .navigationTitle(week ? "Week" : "Today")   // the dates are in the week bar, which follows the arrows
            .toolbar {
                Menu {
                    Button { adding = true } label: { Label("Add event", systemImage: "calendar.badge.plus") }
                    Button { requesting = true } label: { Label("Request a video call", systemImage: "video.badge.plus") }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("Add")
                .foregroundColor(.usTint)
            }
            .sheet(isPresented: $adding) { AddEventSheet() }
            .sheet(isPresented: $requesting) { AddEventSheet(request: true) }
            .task { await CalendarImport.run(model) }
        }
    }

    private func zone(_ p: Person) -> TimeZone {
        TimeZone(identifier: p == model.who ? model.me.timeZone : model.partner.timeZone) ?? .current
    }

}

// MARK: A20 Day, side by side

private struct DayView: View {
    @EnvironmentObject var model: AppModel
    @State private var editing: Event?
    private let hour: CGFloat = 64

    var body: some View {
        let me = model.who, partner = me.partner
        let myZone = TimeZone(identifier: model.me.timeZone) ?? .current
        let theirZone = TimeZone(identifier: model.partner.timeZone) ?? .current
        let dayStart = Calendar.current.startOfDay(for: .now)

        VStack(spacing: 0) {
            HStack {
                Text(model.me.city.isEmpty ? "Here" : model.me.city).frame(width: 52, alignment: .leading)
                label("You", me.color)
                label(partner.name, partner.color)
                Text(model.partner.city.isEmpty ? "There" : model.partner.city).frame(width: 52, alignment: .trailing)
            }
            .font(.footnote.weight(.semibold)).foregroundColor(.usInk2).padding(.horizontal, 20).padding(.bottom, 8)

            let allDay = model.calendarEvents.filter { $0.allDay == true && $0.end > dayStart && $0.start < dayStart.addingTimeInterval(86400) }
            if !allDay.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(allDay) { e in
                            Text(e.title).font(.footnote.weight(.semibold)).foregroundColor(e.owner.ink)
                                .padding(.horizontal, 10).frame(height: 28)
                                .background(e.owner.soft, in: Capsule())
                                .contextMenu { EventMenu(id: e.id, at: e.start, editing: $editing) }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 8)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { h in
                                let t = dayStart.addingTimeInterval(Double(h) * 3600)
                                HStack(alignment: .top) {
                                    Text(Overlap.hhmm(t, myZone.identifier)).frame(width: 52, alignment: .leading)
                                    Hairline().padding(.top, 8)
                                    Text(Overlap.hhmm(t, theirZone.identifier)).frame(width: 52, alignment: .trailing)
                                }
                                .font(.footnote.monospacedDigit()).foregroundColor(.usInk3)
                                .frame(height: hour, alignment: .top).id(h)
                            }
                        }
                        GeometryReader { geo in
                            let colW = (geo.size.width - 104 - 16) / 2
                            ForEach(blocks(dayStart)) { b in
                                block(b, me: me)
                                    .frame(width: b.span ? colW * 2 + 8 : colW, height: max(22, b.height * hour - 2))   // 2 pt gap between back-to-back events
                                    .offset(x: 56 + (b.column == 1 && !b.span ? colW + 8 : 0), y: b.top * hour + 8)
                            }
                            if let o = Overlap.next(me: model.me, partner: model.partner, events: model.calendarEvents), Calendar.current.isDateInToday(o.start) {
                                Text("Both free until \(Overlap.hhmm(o.end, myZone.identifier))")
                                    .font(.footnote.weight(.semibold)).foregroundColor(.usLive)
                                    .padding(.horizontal, 10).frame(height: 26).background(Color.usLive.opacity(0.12), in: Capsule())
                                    .offset(x: 56, y: o.start.timeIntervalSince(dayStart) / 3600 * hour + 8)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .onAppear { proxy.scrollTo(max(0, Calendar.current.component(.hour, from: .now) - 1), anchor: .top) }
            }
        }
        .sheet(item: $editing) { AddEventSheet(editing: $0) }
        #if DEBUG   // UI tests: back-to-back half hours and an hour, starting this hour
        .onAppear {
            guard ProcessInfo.processInfo.arguments.contains("-backToBack"), !model.events.contains(where: { $0.title == "Touchpoint" }) else { return }
            let h = Calendar.current.dateInterval(of: .hour, for: .now)!.start
            for (t, a, b) in [("Standup", 0.0, 0.5), ("Review", 1, 1.5), ("Touchpoint", 1.5, 1.92), ("Lecture", 2, 3)] {
                model.events.append(Event(owner: model.who, title: t, start: h.addingTimeInterval(a * 3600), end: h.addingTimeInterval(b * 3600)))
            }
        }
        #endif
    }

    private func label(_ t: String, _ c: Color) -> some View {
        HStack(spacing: 6) { Circle().fill(c).frame(width: 8, height: 8); Text(t) }.frame(maxWidth: .infinity)
    }

    struct Block: Identifiable { let id: UUID; let start: Date; let title: String; let detail: String; let top: Double; let height: Double
        let column: Int; let span: Bool; let owner: Person; let asleep: Bool }

    private func blocks(_ dayStart: Date) -> [Block] {
        let dayEnd = dayStart.addingTimeInterval(86400)
        var out = model.calendarEvents.filter { $0.end > dayStart && $0.start < dayEnd && $0.allDay != true }.map { e in
            Block(id: e.id, start: e.start, title: model.callLabel(e).map { "\(e.title) · \($0)" } ?? e.title, detail: "\(Overlap.hhmm(e.start, model.me.timeZone))–\(Overlap.hhmm(e.end, model.me.timeZone))",
                  top: max(0, e.start.timeIntervalSince(dayStart) / 3600), height: min(e.end, dayEnd).timeIntervalSince(max(e.start, dayStart)) / 3600,
                  column: e.owner == model.who ? 0 : 1, span: e.shared, owner: e.owner, asleep: false)
        }
        return out
    }

    @ViewBuilder private func block(_ b: Block, me: Person) -> some View {
        let short = b.height * hour < 48   // ponytail: under ~45 min only the title fits; its place on the grid gives the time
        VStack(alignment: .leading, spacing: 2) {
            if short {
                Text(b.title).font(.footnote.weight(.semibold)).lineLimit(1)
            } else if b.asleep {
                Label("Asleep", systemImage: "moon").font(.footnote.weight(.semibold)).foregroundColor(.usInk2)
            } else {
                HStack(spacing: 4) {
                    if b.span { Image(systemName: "video") }
                    Text(b.title).fontWeight(.semibold)
                }
                .font(.footnote)
                if b.title != "Busy" {
                    Text(b.detail).font(.caption).foregroundColor(.usInk2)
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, short ? 3 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundColor(b.asleep ? .usInk2 : b.owner.ink)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(
                b.span ? AnyShapeStyle(LinearGradient(colors: [Color.partnerASoft, .partnerBSoft], startPoint: .leading, endPoint: .trailing))
                : b.asleep ? AnyShapeStyle(Color.usFill) : AnyShapeStyle(b.owner.soft))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))   // never spill into the next event
        .accessibilityElement(children: .combine).accessibilityLabel("\(b.title), \(b.detail)")
        .contextMenu { EventMenu(id: b.id, at: b.start, editing: $editing) }
    }
}

// MARK: G4 Week

private struct WeekView: View {
    @EnvironmentObject var model: AppModel
    @State private var editing: Event?
    @State private var week = 0   // -1 last week, 0 this week, 1 next week
    let zone: TimeZone
    private let hour: CGFloat = 26

    var body: some View {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        cal.firstWeekday = 2
        let start = cal.date(byAdding: .weekOfYear, value: week, to: cal.dateInterval(of: .weekOfYear, for: .now)!.start)!
        let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: start)! }   // not +86400: clock changes

        // Open at 06:00, or earlier if something this week starts earlier.
        let earliest = model.calendarEvents.filter { $0.end > start && $0.start < start.addingTimeInterval(7 * 86400) && $0.kind != .visit && $0.allDay != true }
            .map { cal.component(.hour, from: $0.start) }.min() ?? 6
        let range = "\(days[0].formatted(Date.FormatStyle(timeZone: zone).day().month())) – \(days[6].formatted(Date.FormatStyle(timeZone: zone).day().month()))"
        return VStack(spacing: 4) {
        HStack {
            Button { week -= 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 32) }
                .disabled(week == -1).accessibilityLabel("Previous week")
            Spacer()
            Text("\(week == 0 ? "This week" : week < 0 ? "Last week" : "Next week") · \(range)").font(.subheadline.weight(.semibold))
            Spacer()
            Button { week += 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 32) }
                .disabled(week == 1).accessibilityLabel("Next week")
        }
        .padding(.horizontal, 8)
        ScrollViewReader { proxy in ScrollView {
            LazyVStack(spacing: 6, pinnedViews: .sectionHeaders) { Section {
                HStack(alignment: .top, spacing: 4) {
                    VStack(spacing: 0) {
                        ForEach(Array(stride(from: 0, through: 22, by: 2)), id: \.self) { h in
                            Text(String(format: "%02d", h)).font(.caption2).foregroundColor(.usInk3).frame(width: 24, height: hour * 2, alignment: .top).id(h)
                        }
                    }
                    ForEach(days, id: \.self) { d in
                        ZStack(alignment: .top) {
                            RoundedRectangle(cornerRadius: 6).fill(Color.usFill.opacity(0.5))
                            ForEach(model.calendarEvents.filter { $0.start < d.addingTimeInterval(86400) && $0.end > d && $0.kind != .visit && $0.allDay != true }) { e in
                                let top = max(0, e.start.timeIntervalSince(d) / 3600)
                                let len = max(0.5, min(e.end, d.addingTimeInterval(86400)).timeIntervalSince(max(e.start, d)) / 3600)
                                eventBlock(e).frame(height: CGFloat(len) * hour).offset(y: CGFloat(top) * hour)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: hour * 24, alignment: .top)
                        .clipped()
                    }
                }
                Text("Hatched = \(model.who.partner.name)’s “busy only”. Gradient = shared.").font(.footnote).foregroundColor(.usInk2).padding(.top, 8)
            } header: {
                HStack(alignment: .top, spacing: 4) {   // day letters (and all-day events) stay put while the hours scroll
                    Color.clear.frame(width: 24, height: 1)
                    ForEach(days, id: \.self) { d in
                        VStack(spacing: 3) {
                            Text(d.formatted(Date.FormatStyle(timeZone: zone).weekday(.narrow).day()))
                                .font(.caption.weight(cal.isDateInToday(d) ? .bold : .regular))
                            ForEach(model.calendarEvents.filter { $0.allDay == true && $0.start < d.addingTimeInterval(86400) && $0.end > d }) { e in
                                eventBlock(e).frame(height: 16)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 6).background(Color.usBg)
            } }
            .padding(.horizontal, 20)
        }
        .onAppear {   // one row above the target: the pinned day letters cover the top row
            let row = min(6, earliest / 2 * 2) - 2
            if row > 0 { proxy.scrollTo(row, anchor: .top) }
        }
        }
        }
        // Swipe sideways for last / next week, like Calendar.
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
            guard abs(v.translation.width) > abs(v.translation.height) * 2 else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                if v.translation.width < 0, week < 1 { week += 1 } else if v.translation.width > 0, week > -1 { week -= 1 }
            }
        })
        .sheet(item: $editing) { AddEventSheet(editing: $0) }
    }

    @ViewBuilder private func eventBlock(_ e: Event) -> some View {
        let busyOnly = e.title == "Busy" && e.owner != model.who
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(e.shared ? AnyShapeStyle(LinearGradient(colors: [.partnerA, .partnerB], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(e.owner.soft))
            .overlay { if busyOnly { Hatch().stroke(e.owner.color.opacity(0.35), lineWidth: 1).clipShape(RoundedRectangle(cornerRadius: 5)) } }
            .overlay(alignment: .topLeading) {
                if !busyOnly {
                    Text(e.title).font(.system(size: 8, weight: .semibold)).foregroundColor(e.shared ? .white : e.owner.ink).padding(2)
                }
            }
            .accessibilityElement().accessibilityLabel(e.title)
            .contextMenu { EventMenu(id: e.id, at: e.start, editing: $editing) }   // the day view only shows today
    }
}

private struct Hatch: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        var x = -r.height
        while x < r.width { p.move(to: CGPoint(x: x, y: r.height)); p.addLine(to: CGPoint(x: x + r.height, y: 0)); x += 6 }
        return p
    }
}

// MARK: Add an event (your own) or request a video call (needs their yes)

struct AddEventSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var request = false
    var editing: Event?              // set: edit this event (the whole series if it repeats)
    @State private var title = ""
    @FocusState private var typing: Bool
    // The next whole hour (22:03 → 23:00), not the next "minute 0" after an hour from now.
    @State private var start = (Calendar.current.dateInterval(of: .hour, for: .now)?.start ?? .now).addingTimeInterval(3600)
    @State private var end = (Calendar.current.dateInterval(of: .hour, for: .now)?.start ?? .now).addingTimeInterval(7200)
    @State private var allDay = false
    @State private var repeats = ""
    @State private var days: Set<Int> = []
    @State private var endsRepeat = false
    @State private var until = Calendar.current.date(byAdding: .month, value: 3, to: .now) ?? .now

    init(request: Bool = false, editing: Event? = nil) {
        self.request = request
        self.editing = editing
        guard let e = editing else { return }
        _title = State(initialValue: e.title)
        _start = State(initialValue: e.start)
        // All-day ends are the next midnight; the picker shows the last day instead.
        _end = State(initialValue: e.allDay == true ? e.end.addingTimeInterval(-86400) : e.end)
        _allDay = State(initialValue: e.allDay == true)
        _repeats = State(initialValue: e.repeats ?? "")
        _days = State(initialValue: Set(e.repeatDays ?? []))
        _endsRepeat = State(initialValue: e.repeatUntil != nil)
        if let u = e.repeatUntil { _until = State(initialValue: u) }
    }

    private var canSave: Bool {
        request || (!title.trimmingCharacters(in: .whitespaces).isEmpty && (repeats != "days" || !days.isEmpty))
    }

    var body: some View {
        let partner = model.who.partner
        NavigationStack {
            Form {
                Section {
                    TextField(request ? "Video call" : "What’s happening?", text: $title).font(.title3.weight(.semibold))
                        .focused($typing).submitLabel(.done).onSubmit { typing = false }   // return puts the keyboard away
                } footer: {
                    if !request { Text(model.me.shares.calendarTitles ? "\(partner.name) sees this title." : "\(partner.name) sees this as “Busy”. Change it in Settings.") }
                }
                Section {
                    if !request { Toggle("All day", isOn: $allDay) }
                    DatePicker("Starts", selection: $start, displayedComponents: allDay ? .date : [.date, .hourAndMinute])
                        .onChange(of: start) { if end < $0 { end = allDay ? $0 : $0.addingTimeInterval(3600) } }
                    DatePicker("Ends", selection: $end, in: start..., displayedComponents: allDay ? .date : [.date, .hourAndMinute])
                } footer: {
                    let theirs = model.partner.timeZone
                    if theirs != model.me.timeZone && !allDay {
                        Text("That’s \(Overlap.hhmm(start, theirs))–\(Overlap.hhmm(end, theirs)) for \(partner.name).")
                    }
                }
                if !request {
                    Section {
                        Picker("Repeat", selection: $repeats) { ForEach(Event.repeatOptions, id: \.0) { Text($0.1).tag($0.0) } }
                        if repeats == "days" {
                            HStack(spacing: 6) {
                                // Monday first; 1 = Sunday in Calendar's numbering.
                                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in
                                    let on = days.contains(d)
                                    Button { if on { days.remove(d) } else { days.insert(d) } } label: {
                                        Text(Calendar.current.veryShortStandaloneWeekdaySymbols[d - 1])
                                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 34)
                                            .background(on ? Color.usTint : Color.usFill, in: Circle())
                                            .foregroundColor(on ? .white : .usInk)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(Calendar.current.weekdaySymbols[d - 1])
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                        }
                        if !repeats.isEmpty {
                            Toggle("End repeat", isOn: $endsRepeat)
                            if endsRepeat { DatePicker("Until", selection: $until, in: start..., displayedComponents: .date) }
                        }
                    } footer: {
                        if !repeats.isEmpty { Text(editing == nil ? "Added once; shows on every matching day. Long-press one to edit or delete it." : "Changes apply to every repeat.") }
                    }
                }
            }
            .tint(.usTint)
            .scrollContentBackground(.hidden)
            .background(Color.usBg.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(request ? "Video call with \(partner.name)" : editing == nil ? "New event" : "Edit event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(request ? "Send request" : editing == nil ? "Add" : "Save") { add() }.fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
        }
    }

    private func add() {
        let t = title.trimmingCharacters(in: .whitespaces)
        if request {
            model.requestCall(Event(owner: model.who, title: t.isEmpty ? "Video call" : t, start: start, end: end,
                                    kind: .call, shared: true, request: true))
            return dismiss()
        }
        var e = editing ?? Event(owner: model.who, title: t, start: start, end: end)
        e.title = t
        let cal = Calendar.current
        if allDay {
            e.start = cal.startOfDay(for: start)
            e.end = cal.startOfDay(for: max(end, start)).addingTimeInterval(86400)
        } else {
            e.start = start; e.end = max(end, start.addingTimeInterval(900))
        }
        e.allDay = allDay ? true : nil
        e.repeats = repeats.isEmpty ? nil : repeats
        e.repeatDays = repeats == "days" ? days.sorted() : nil
        e.repeatUntil = repeats.isEmpty || !endsRepeat ? nil : until
        if editing == nil { e.skips = nil }
        if let i = model.events.firstIndex(where: { $0.id == e.id }) { model.events[i] = e } else { model.events.append(e) }
        dismiss()
    }
}

/// Long-press menu on one of my events: edit, delete this repeat, or delete it all.
struct EventMenu: View {
    @EnvironmentObject var model: AppModel
    let id: UUID
    let at: Date                     // this occurrence's start
    @Binding var editing: Event?

    var body: some View {
        if let e = model.events.first(where: { $0.id == id }), e.owner == model.who, e.imported != true {
            if e.request != true { Button { editing = e } label: { Label("Edit", systemImage: "pencil") } }
            if e.repeats != nil {
                Button(role: .destructive) {
                    if let i = model.events.firstIndex(where: { $0.id == id }) { model.events[i].skips = (model.events[i].skips ?? []) + [at] }
                } label: { Label("Delete this one", systemImage: "minus.circle") }
                Button(role: .destructive) { model.events.removeAll { $0.id == id } } label: { Label("Delete all repeats", systemImage: "trash") }
            } else {
                Button(role: .destructive) { model.events.removeAll { $0.id == id } } label: { Label("Delete event", systemImage: "trash") }
            }
        }
    }
}

/// Call requests from the other person that still need an answer.
struct CallRequests: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let pending = model.events.filter { $0.request == true && $0.owner != model.who && model.answer($0) == nil && $0.end > .now }
        ForEach(pending) { e in
            VStack(alignment: .leading, spacing: 8) {
                Label("\(model.who.partner.name) wants a video call", systemImage: "video").font(.subheadline.weight(.semibold))
                    .foregroundColor(model.who.partner.ink)
                Text(e.title).font(.headline)
                Text("\(e.start.formatted(.dateTime.weekday(.wide).day().month())) · \(Overlap.hhmm(e.start, model.me.timeZone))–\(Overlap.hhmm(e.end, model.me.timeZone)) your time")
                    .font(.subheadline).foregroundColor(.usInk2)
                HStack {
                    Button("Decline") { model.answerCall(e, accept: false) }
                        .buttonStyle(.bordered).tint(.usInk2)
                    Button("Accept") { model.answerCall(e, accept: true) }
                        .buttonStyle(.borderedProminent).tint(.usTint)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(model.who.partner.soft, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .padding(.horizontal, 20)
        }
    }
}

extension AppModel {
    /// What the calendar shows: declined calls vanish for the person who was asked; everything else stays.
    var calendarEvents: [Event] {
        // ponytail: repeats expanded for a month back and four months ahead; widen if anyone scrolls further.
        events.filter { e in !(e.request == true && e.owner != who && answer(e) == "declined") }
            .flatMap { $0.occurrences(from: .now.addingTimeInterval(-31 * 86400), to: .now.addingTimeInterval(124 * 86400)) }
    }

    func callLabel(_ e: Event) -> String? {
        guard e.request == true else { return nil }
        switch answer(e) {
        case "accepted": return "accepted"
        case "declined": return "declined"
        default: return e.owner == who ? "waiting for \(who.partner.name)" : "needs your answer"
        }
    }
}

// MARK: V1 Visit mode

struct VisitView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let visit = model.events.first { $0.kind == .visit && $0.start <= .now && $0.end >= .now }
        let day = visit.map { (Calendar.current.dateComponents([.day], from: $0.start, to: .now).day ?? 0) + 1 }
        let total = visit.map { Calendar.current.dateComponents([.day], from: $0.start, to: $0.end).day ?? 0 }
        let next = model.events.filter { $0.shared && $0.start > .now && $0.kind != .visit }.sorted { $0.start < $1.start }.prefix(3)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: -14) {
                Circle().fill(Color.partnerA).frame(width: 44, height: 44)
                Circle().fill(Color.partnerB).frame(width: 44, height: 44).opacity(0.88)
            }
            Text("Together in \(model.me.city)").font(.system(size: 40, design: .serif)).padding(.top, 18)
            Text([day.flatMap { d in total.map { "Day \(d) of \($0)" } }, model.me.tempC.map { "\($0)°" }, "one time zone"]
                .compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 19)).foregroundColor(.usInk2).padding(.top, 8)
            VStack(spacing: 0) {
                ForEach(next) { e in
                    HStack {
                        Circle().fill(LinearGradient(colors: [.partnerA, .partnerB], startPoint: .leading, endPoint: .trailing)).frame(width: 8, height: 8)
                        Text(e.title)
                        Spacer()
                        Text(e.start.formatted(.dateTime.weekday().hour().minute())).foregroundColor(.usInk2)
                    }
                    .padding(.vertical, 12)
                    Hairline()
                }
            }
            .padding(.top, 24)
            Text("Location sharing pauses while you’re together. Turn it back on in Settings.")
                .font(.footnote).foregroundColor(.usInk2).padding(.top, 16)
        }
    }
}

