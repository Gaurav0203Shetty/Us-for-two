import SwiftUI
import UserNotifications

// MARK: Hold: both thumbs down at once → the same heartbeat on both phones

struct HoldScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var pressing = false
    @State private var pulse = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var partner: Person { model.who.partner }
    /// A stale `holding` (app killed mid-hold) stops counting after 25 s; holders refresh it every 10 s.
    private var partnerHolding: Bool {
        guard Sync.isConfigured else { return true }   // demo partner always holds back
        return (model.partner.holding ?? .distantPast) > .now.addingTimeInterval(-25)
    }
    private var both: Bool { pressing && partnerHolding }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            Text(both ? "Holding \(partner.name)"
                 : pressing ? "Waiting for \(partner.name) to hold on too…"
                 : partnerHolding ? "\(partner.name) is holding on. Put your thumb down."
                 : "Hold your thumb on the circle")
                .font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            Circle()
                .fill(LinearGradient(colors: [model.who.soft, partner.soft], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(both ? partner.ink : model.who.ink.opacity(pressing ? 1 : 0.3), lineWidth: 3))
                .overlay(Image(systemName: both ? "heart.fill" : "hand.point.up.left").font(.system(size: 44)).foregroundColor(partner.ink))
                .frame(width: 230, height: 230)
                .scaleEffect(both && pulse ? 1.06 : 1)
                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if !pressing { start() } }.onEnded { _ in stop() })
                .accessibilityLabel("Hold").accessibilityAddTraits(.isButton)
            Text("Only works while you both hold. Haptics need a real iPhone.").font(.footnote).foregroundColor(.usInk2)
            Spacer()
        }
        .padding(28)
        .foregroundColor(.usInk)
        .frame(maxWidth: .infinity)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("Hold").navigationBarTitleDisplayMode(.inline)
        .onReceive(tick) { now in
            guard pressing else { return }
            if Int(now.timeIntervalSince1970) % 10 == 0 { model.me.holding = .now }
            if both { beat() }
        }
        .onDisappear { stop() }
    }

    private func start() {
        pressing = true
        model.me.holding = .now
        // ponytail: one "holding on" push per 10 min, so a long hold can't spam.
        let last = UserDefaults.standard.double(forKey: "lastHoldPush")
        if !partnerHolding && Date.now.timeIntervalSince1970 - last > 600 {
            UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "lastHoldPush")
            Sync.shared.send(.hold)
        }
    }

    private func stop() {
        guard pressing else { return }
        pressing = false
        model.me.holding = nil
    }

    private func beat() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        withAnimation(.easeOut(duration: 0.15)) { pulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7)
            withAnimation(.easeIn(duration: 0.4)) { pulse = false }
        }
    }
}

// MARK: Check-in: how I'm really doing, and what would help

struct CheckInSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var feeling: String?
    @State private var need: String?
    @State private var range = 0                     // today, week, month
    @AppStorage("checkInReminder") private var reminder = "off"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("How are you, really?").font(.title3.weight(.semibold))
                    FlowLayout(spacing: 8) {
                        ForEach(CheckIn.feelings, id: \.self) { f in
                            Button { feeling = f } label: { Text(f).chip(selected: feeling == f) }
                        }
                    }
                    Text("Anything that would help? (optional)").font(.subheadline).foregroundColor(.usInk2)
                    FlowLayout(spacing: 8) {
                        ForEach(CheckIn.needs, id: \.self) { n in
                            Button { need = need == n ? nil : n } label: { Text(n).chip(selected: need == n) }
                        }
                    }
                    PrimaryButton("Share with \(model.who.partner.name)") { share() }
                        .disabled(feeling == nil).opacity(feeling == nil ? 0.45 : 1)

                    Hairline().padding(.vertical, 6)
                    Picker("Range", selection: $range) { Text("Today").tag(0); Text("Week").tag(1); Text("Month").tag(2) }
                        .pickerStyle(.segmented)
                    history("You", model.me.checkIns)
                    history(model.who.partner.name, model.partner.checkIns)

                    Picker("Remind me to check in", selection: $reminder) {
                        Text("Never").tag("off"); Text("Daily, 21:00").tag("daily")
                        Text("Sundays").tag("weekly"); Text("1st of the month").tag("monthly")
                    }
                    .onChange(of: reminder) { CheckInReminder.schedule($0, partner: model.who.partner.name) }
                }
                .padding(24)
            }
            .foregroundColor(.usInk)
            .background(Color.usBg.ignoresSafeArea())
            .navigationTitle("Check in").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .tint(.usTint)
    }

    @ViewBuilder private func history(_ who: String, _ all: [CheckIn]) -> some View {
        let since = range == 0 ? Calendar.current.startOfDay(for: .now) : .now.addingTimeInterval(range == 1 ? -7 * 86400 : -31 * 86400)
        let list = all.filter { $0.at >= since }
        VStack(alignment: .leading, spacing: 6) {
            Text(who).font(.footnote.weight(.semibold)).foregroundColor(.usInk2)
            if list.isEmpty {
                Text("No check-ins yet").font(.subheadline).foregroundColor(.usInk3)
            } else if range == 0 {
                ForEach(list.reversed(), id: \.at) { c in Text("\(Overlap.hhmm(c.at, model.me.timeZone))  \(c.line)").font(.subheadline) }
            } else {
                let counts = Dictionary(grouping: list, by: \.feeling).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
                FlowLayout(spacing: 6) { ForEach(counts, id: \.0) { f, n in Text("\(f) ×\(n)").chip() } }
            }
        }
    }

    private func share() {
        guard let feeling else { return }
        let c = CheckIn(feeling: feeling, need: need)
        model.me.checkIns = Array((model.me.checkIns + [c]).suffix(62))   // a month of history at two a day
        Sync.shared.send(.checkIn(c.line))
        self.feeling = nil; need = nil
    }
}

enum CheckInReminder {
    static func schedule(_ how: String, partner: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["checkin"])
        var when = DateComponents()
        switch how {
        case "daily": when.hour = 21
        case "weekly": when.weekday = 1; when.hour = 20
        case "monthly": when.day = 1; when.hour = 20
        default: return
        }
        let content = UNMutableNotificationContent()
        content.title = "How are you, really?"
        content.body = "A quick check-in so \(partner) knows."
        center.add(UNNotificationRequest(identifier: "checkin", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
    }
}
