import SwiftUI
import MapKit
import UserNotifications

/// Getting started, screens 1.1–1.7 of the design. Same flow on both phones.
struct SetupFlow: View {
    enum Step { case welcome, name, nickname, appearance, pair, location, notifications, home, gotHome }

    @State private var step = Step.welcome
    @AppStorage("setupDone") private var setupDone = false

    /// Already paired (or the other phone joined mid-setup): there's no pairing step to go back to.
    private var paired: Bool { UserDefaults.standard.string(forKey: "pairId") != nil }

    /// Where Back goes from each step. Name and pair draw their own Back (pair's also steps out of its sub-screens).
    private var previous: Step? {
        switch step {
        case .nickname: .name
        case .appearance: .nickname
        case .location: paired ? .appearance : .pair
        case .notifications: .location
        case .home: .notifications
        case .gotHome: .home
        default: nil
        }
    }

    var body: some View {
        Group {
            switch step {
            case .welcome: WelcomeScreen { step = .name }
            case .name: NameScreen(back: { step = .welcome }) { step = .nickname }
            case .nickname: NicknameScreen { step = .appearance }
            case .appearance: AppearanceScreen { step = paired ? .location : .pair }
            case .pair: PairScreen(back: { step = .appearance }) { step = .location }
            case .location: LocationScreen { step = .notifications }
            case .notifications: NotificationsScreen { step = .home }
            case .home: HomeScreen { step = .gotHome }
            case .gotHome: GotHomeScreen { setupDone = true }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let previous {
                HStack {
                    Button { step = previous } label: {
                        HStack(spacing: 2) { Image(systemName: "chevron.left").font(.system(size: 22, weight: .semibold)); Text("Back") }
                            .foregroundColor(.usTint)
                    }
                    Spacer()
                }
                .frame(height: 44).padding(.leading, 10)
                .background(Color.usBg)
            }
        }
        .background(DismissKeyboardOnTap())
        .animation(.default, value: step)
    }
}

/// Keeps one CLLocationManager alive for the permission prompts and Transit's "where am I".
@MainActor final class LocationPermission {
    static let shared = CLLocationManager()

    /// A fresh position for Transit. `location` alone is only the last cached fix, which can be nil
    /// on a fresh install, so start updates and wait up to 4 s for one.
    static func here() async -> CLLocationCoordinate2D? {
        shared.desiredAccuracy = kCLLocationAccuracyHundredMeters
        shared.startUpdatingLocation()
        for _ in 0..<50 {   // up to 10 s: a cold first fix can be slow
            if let l = shared.location, l.timestamp > .now.addingTimeInterval(-120) { return l.coordinate }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        return shared.location?.coordinate
    }
}

// MARK: 1.1 Welcome

private struct WelcomeScreen: View {
    let next: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            HStack(spacing: -26) {
                Circle().fill(Color.partnerA).frame(width: 72, height: 72)
                Circle().fill(Color.partnerB).frame(width: 72, height: 72).opacity(0.88)
            }
            VStack(alignment: .leading, spacing: 14) {
                Text("Us").font(.system(size: 68, design: .serif)).tracking(-1.5)
                Text("A quiet place for two, and a calm way to get around.")
                    .font(.system(size: 21)).foregroundColor(.usInk2)
            }
            .padding(.top, 32)
            Spacer()
            VStack(spacing: 14) {
                Button(action: next) {
                    Text("Get started").font(.system(size: 19, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 54).foregroundColor(.usOnTint)
                        .background(Color.usTint, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
                }
                Text("No account. Just a code between the two of you.").font(.footnote).foregroundColor(.usInk2)
            }
        }
        .padding(.horizontal, 28).padding(.bottom, 28)
        .foregroundColor(.usInk)
        .background(LinearGradient(stops: [.init(color: Color.blushTall[0], location: 0),
                                           .init(color: Color.blushTall[1], location: 0.45),
                                           .init(color: Color.blushTall[2], location: 0.8)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }
}

// MARK: Your name (asked before pairing; nothing about either person is assumed)

private struct NameScreen: View {
    let back: () -> Void
    let next: () -> Void
    @AppStorage("myName") private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: back) {
                HStack(spacing: 2) { Image(systemName: "chevron.left").font(.system(size: 22, weight: .semibold)); Text("Back") }
                    .foregroundColor(.usTint)
            }
            .frame(height: 44).padding(.leading, -18)

            Text("What’s your name?").font(.screenTitle).padding(.top, 16)
            Text("Your person sees it on their phone.").font(.body).foregroundColor(.usInk2).padding(.top, 10)
            TextField("", text: $name)
                .font(.system(size: 30, weight: .semibold))
                .textContentType(.givenName)
                .focused($focused)
                .padding(.vertical, 10).padding(.top, 28)
                .overlay(alignment: .bottom) { Color.usTint.frame(height: 2) }
            Spacer()
            let ready = !name.trimmingCharacters(in: .whitespaces).isEmpty
            PrimaryButton("Continue") { name = name.trimmingCharacters(in: .whitespaces); next() }
                .disabled(!ready).opacity(ready ? 1 : 0.45)
        }
        .padding(.horizontal, 28).padding(.bottom, 16)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .onAppear { focused = name.isEmpty }
    }
}

// MARK: What you call them (only on this phone)

private struct NicknameScreen: View {
    let next: () -> Void
    @State private var text = UserDefaults.standard.string(forKey: "partnerNickname") ?? ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("What do you call them?").font(.screenTitle).padding(.top, 16)
            Text("Shown instead of their name, only on your phone. Leave it empty to use their name.")
                .font(.body).foregroundColor(.usInk2).padding(.top, 10)
            TextField("e.g. my babygurl, my man", text: $text)
                .font(.system(size: 26, weight: .semibold))
                .focused($focused).submitLabel(.done).onSubmit(save)
                .padding(.vertical, 10).padding(.top, 28)
                .overlay(alignment: .bottom) { Color.usTint.frame(height: 2) }
            Spacer()
            VStack(spacing: 4) {
                PrimaryButton("Continue", action: save)
                QuietButton("Skip, use their name") { text = ""; save() }
            }
        }
        .padding(.horizontal, 28).padding(.bottom, 16)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .onAppear { focused = true }
    }

    private func save() { Person.setNickname(text); next() }
}

// MARK: 1.2 Pair with a code

private struct PairScreen: View {
    let back: () -> Void
    let next: () -> Void
    private let partner = Person.me.partner
    // ponytail: local code until the backend exists; it will issue single-use 24 h codes.
    @AppStorage("myCode") private var myCode = PairScreen.newCode()
    @State private var entered = ""
    /// nil: asking "create or have one?"; true: showing my code; false: typing theirs.
    @State private var creating: Bool?

    static func newCode() -> String {
        String((0..<6).map { _ in "ABCDEFGHJKMNPQRSTUVWXYZ23456789".randomElement()! })
    }
    static func spaced(_ code: String) -> String {
        code.count > 3 ? "\(code.prefix(3)) \(code.dropFirst(3))" : code
    }
    private var enteredCount: Int { entered.filter { $0 != " " }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { if creating == nil { back() } else { creating = nil; failed = false } } label: {
                HStack(spacing: 2) { Image(systemName: "chevron.left").font(.system(size: 22, weight: .semibold)); Text("Back") }
                    .foregroundColor(.usTint)
            }
            .frame(height: 44).padding(.leading, -18)

            switch creating {
            case nil: choose
            case true?: create
            case false?: join
            }
        }
        .padding(.horizontal, 28).padding(.bottom, 16)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .onAppear { (Sync.shared.backend as? FirebaseSync)?.onPaired = next }   // the other phone entered my code
        .onDisappear { (Sync.shared.backend as? FirebaseSync)?.onPaired = nil }   // already moved on: pairing later mustn't jump setup back
    }

    @ViewBuilder private var choose: some View {
        Text("Pair with your person").font(.screenTitle).padding(.top, 16)
        Text("One of you makes a code, the other types it in. No account needed.")
            .font(.body).foregroundColor(.usInk2).padding(.top, 10)
        VStack(spacing: 12) {
            ChoiceRow(title: "Create a code", detail: "You go first and send it to \(partner.name)", selected: false) { startCreating() }
            ChoiceRow(title: "I have a code", detail: "\(partner.name) already sent you one", selected: false) { creating = false }
        }
        .padding(.top, 32)
        Spacer()
    }

    @ViewBuilder private var create: some View {
        Text("Your code").font(.screenTitle).padding(.top, 16)
        Text("Send \(partner.name) this code. It works once, for 24 hours.")
            .font(.body).foregroundColor(.usInk2).padding(.top, 10)
        Text(Self.spaced(myCode)).font(.system(size: 52, weight: .semibold, design: .rounded)).tracking(8)
            .padding(.top, 44)
        ShareLink(item: Self.spaced(myCode)) {
            Label("Share code", systemImage: "square.and.arrow.up").font(.body.weight(.semibold)).foregroundColor(.usTint)
        }
        .padding(.top, 14)
        HStack(spacing: 10) {
            ProgressView()
            Text("Waiting for \(partner.name) to type it in. You can carry on; you’ll pair as soon as they do.")
                .font(.subheadline).foregroundColor(.usInk2)
        }
        .padding(.top, 44)
        Spacer()
        PrimaryButton("Continue", action: next)
    }

    @ViewBuilder private var join: some View {
        Text("Type their code").font(.screenTitle).padding(.top, 16)
        Text("The 6 letters and numbers \(partner.name) sent you.").font(.body).foregroundColor(.usInk2).padding(.top, 10)
        TextField("", text: $entered)
            .font(.system(size: 30, weight: .semibold, design: .rounded)).tracking(6)
            .textInputAutocapitalization(.characters).autocorrectionDisabled()
            .onChange(of: entered) { new in
                // Keep only the 6 letters/digits; inserting a space mid-typing used to drop fast keystrokes.
                let clean = String(new.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
                if clean != new { entered = clean }
            }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) { Color.usTint.frame(height: 2) }
            .padding(.top, 44)
        if failed { Text("That code didn’t work. Check it, or ask for a new one.").font(.footnote).foregroundColor(.usCancel).padding(.top, 10) }
        Spacer()
        PrimaryButton("Pair with \(partner.name)") { Task { await pair() } }
            .disabled(enteredCount != 6)
            .opacity(enteredCount == 6 ? 1 : 0.45)
    }

    private func startCreating() {
        creating = true
        guard let fb = Sync.shared.backend as? FirebaseSync else { return }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)   // wait for anonymous sign-in
            fb.createCode(myCode, me: Person.me)
        }
    }

    @State private var failed = false

    private func pair() async {
        // Without a backend (simulator, no GoogleService-Info.plist) any code pairs locally.
        guard let fb = Sync.shared.backend as? FirebaseSync else { next(); return }
        if entered == "DEMO42" {   // App Review: a pretend partner on this phone, nothing goes online
            UserDefaults.standard.set(true, forKey: "demoMode")
            UserDefaults.standard.set("Sam", forKey: "partnerName")
            Sync.shared.backend = nil
            AppModel.shared.partner = .demo(for: Person.me.partner)
            next(); return
        }
        do { try await fb.join(entered.filter { $0 != " " }); next() } catch { failed = true }
    }
}

// MARK: 1.3 Before the location prompt

private struct LocationScreen: View {
    let next: () -> Void
    private let partner = Person.me.partner

    var body: some View {
        ExplainerPage(symbol: "mappin.and.ellipse", title: "Your location, only when you choose",
                      footnote: "iOS asks next. “While Using the App” is enough for now.",
                      primary: ("Continue", {
                          LocationPermission.shared.requestWhenInUseAuthorization()
                          next()
                      }),
                      secondary: ("Not now", next)) {
            VStack(alignment: .leading, spacing: 22) {
                line("Finds stops near you.", "This part stays on your phone.")
                line("Shares with \(partner.name) if you want.", "Off until you turn it on, for an hour, for today or until you stop.")
                line("Stops with one tap,", "from the banner, any time.")
            }
        }
    }

    private func line(_ bold: String, _ rest: String) -> some View {
        (Text(bold).bold() + Text(" ") + Text(rest).foregroundColor(.usInk2)).font(.body)
    }
}

// MARK: 1.4 Before the notifications prompt

private struct NotificationsScreen: View {
    let next: () -> Void
    private let partner = Person.me.partner

    var body: some View {
        ExplainerPage(symbol: "bell", title: "Little taps, not noise",
                      subtitle: "Only three kinds. Never “come back” reminders.",
                      footnote: "Delivered right away, day or night.",
                      primary: ("Continue", {
                          // Ask, then move on: the system prompt shows over the next screen. Waiting for the answer
                          // left setup frozen when the prompt was slow to appear.
                          Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) }
                          next()
                      }),
                      secondary: ("Not now", next)) {
            VStack(alignment: .leading, spacing: 0) {
                row("❤️  When \(partner.name) sends a heart")
                Hairline()
                row("🏠  When \(partner.they) \(partner.verb("gets", "get")) home")
                Hairline()
                row("🚆  When it’s time to leave")
            }
        }
    }

    private func row(_ text: String) -> some View { Text(text).font(.body).padding(.vertical, 14) }
}

// MARK: 1.5 Where's home?

struct HomeScreen: View {
    let next: () -> Void
    private let me = Person.me
    @State private var query = ""
    @State private var area = ""
    @State private var region: MKCoordinateRegion
    @StateObject private var completer = PlaceCompleter()
    @AppStorage("homeLat") private var homeLat = 0.0
    @AppStorage("homeLon") private var homeLon = 0.0
    @AppStorage("homeRadius") private var homeRadius = 100.0

    /// The circle is fixed on screen (150 pt on a 300 pt-tall map), so zooming the map changes its real size.
    static let mapHeight: CGFloat = 300, circle: CGFloat = 150
    private var radius: Double {
        let metresPerPoint = region.span.latitudeDelta * 111_000 / Self.mapHeight
        return min(max((metresPerPoint * Self.circle / 2 / 10).rounded() * 10, 30), 2000)
    }

    init(next: @escaping () -> Void) {
        self.next = next
        let d = UserDefaults.standard
        let saved = d.double(forKey: "homeLat") == 0 ? nil : CLLocationCoordinate2D(latitude: d.double(forKey: "homeLat"), longitude: d.double(forKey: "homeLon"))
        let start = saved ?? LocationPermission.shared.location?.coordinate ?? Person.me.city
        let r = d.object(forKey: "homeRadius") as? Double ?? 100
        let metres = r * 2 * Self.mapHeight / Self.circle   // map height that makes the circle r metres
        _region = State(initialValue: MKCoordinateRegion(center: start, latitudinalMeters: metres, longitudinalMeters: metres))
    }

    @State private var moved = false   // the person touched the map or picked a place: don't recentre on them

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
        // Top-aligned and never scrolled: when the keyboard opens this area just gets shorter (the map is cut off
        // at the bottom) instead of the whole screen sliding up under the clock.
        ScrollView {
        VStack(alignment: .leading, spacing: 0) {
            Text("Where’s home?").font(.screenTitle)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.usInk2)
                TextField("Street, area or place", text: $query).submitLabel(.search).onSubmit(search)
                    .autocorrectionDisabled()
                    .onChange(of: query) { completer.update($0, near: region.center) }
            }
            .padding(.horizontal, 12).frame(height: 46)
            .background(Color.usFill, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            .padding(.top, 24)
            Map(coordinateRegion: $region)
                .overlay {
                    ZStack {
                        Circle().fill(me.color.opacity(0.22)).overlay(Circle().strokeBorder(me.color, lineWidth: 2))
                            .frame(width: Self.circle, height: Self.circle)
                        Image(systemName: "house.fill").font(.system(size: 28)).foregroundColor(me.color).offset(y: -18)
                    }
                    .allowsHitTesting(false)   // drags and pinches go to the map underneath
                }
                .frame(height: Self.mapHeight)
                .accessibilityLabel("Home map")
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .padding(.top, 16)
                // Suggestions float over the map instead of pushing the page off screen.
                .overlay(alignment: .top) {
                    if !completer.results.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(completer.results.prefix(5), id: \.self) { c in
                                        Button { Task { await choose(c) } } label: { CompletionRow(c: c).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading) }
                                        Hairline()
                            }
                        }
                        .padding(.horizontal, 12)
                        .background(Color.usSurface, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                        .padding(.top, 6).shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                    }

                }
            Text("\(area.isEmpty ? "" : "\(area) · ")Home circle: \(Int(radius)) m radius")
                .font(.subheadline).foregroundColor(.usInk2).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                .accessibilityIdentifier("homeRadius")
            Text("Drag to move it, pinch to make it bigger or smaller.").font(.footnote).foregroundColor(.usInk3).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDisabled(true)
            VStack(spacing: 4) {
                PrimaryButton("This is home") {
                    homeLat = region.center.latitude
                    homeLon = region.center.longitude
                    homeRadius = radius
                    next()
                }
                QuietButton("Skip for now", action: next)
            }
        }
        .padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 16)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .onChange(of: region.center.latitude) { _ in moved = true }
        .task {
            // A fresh install may not have a location fix yet when this opens; centre on it once it arrives.
            guard UserDefaults.standard.double(forKey: "homeLat") == 0, let here = await LocationPermission.here(), !moved else { return }
            region.center = here
            moved = false
        }
    }

    private func choose(_ c: MKLocalSearchCompletion) async {
        completer.clear()
        guard let item = await PlaceCompleter.resolve(c) else { return }
        region.center = item.placemark.coordinate
        area = [item.placemark.subLocality, item.placemark.locality].compactMap { $0 }.joined(separator: ", ")
        query = c.title
        completer.clear()
    }

    private func search() {
        completer.clear()
        Task {
            guard let place = try? await CLGeocoder().geocodeAddressString(query).first,
                  let coord = place.location?.coordinate else { return }
            region.center = coord
            area = [place.subLocality, place.locality].compactMap { $0 }.joined(separator: ", ")
        }
    }
}

// MARK: 1.6 Got home safe

private struct GotHomeScreen: View {
    let next: () -> Void
    private let me = Person.me
    @AppStorage("gotHome") private var gotHome = "undecided"  // automatic | manual | undecided
    @State private var automatic = true

    var body: some View {
        ExplainerPage(symbol: "house", title: "Let \(me.partner.name) know when you’re home?",
                      subtitle: "\(me.partner.they.capitalized) \(me.partner.verb("gets", "get")) “Mischief managed, \(me.name)’s home 🏠”.",
                      primary: ("Continue", {
                          gotHome = automatic ? "automatic" : "manual"
                          if automatic { LocationPermission.shared.requestAlwaysAuthorization() }
                          next()
                      }),
                      secondary: ("Decide later", next)) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 10) {
                    ChoiceRow(title: "Yes, automatically", detail: "Needs location set to “Always”. iOS asks next.",
                              selected: automatic) { automatic = true }
                    ChoiceRow(title: "I’ll tap it myself", detail: "Adds an “I’m home” tap on Us",
                              selected: !automatic) { automatic = false }
                }
                Text("“Always” is only used to notice you’re home. Nothing else is shared. Undo for 30 s each time, or change it in Settings.")
                    .font(.footnote).foregroundColor(.usInk2)
            }
        }
    }
}

// MARK: Light or dark

/// "system" | "light" | "dark", applied at the app root. Changes live while choosing.
enum Appearance {
    static let options = [("system", "Match my iPhone", "Follows Light/Dark in iPhone Settings"),
                          ("light", "Light", "Blush and paper"), ("dark", "Dark", "Easy on the eyes at night")]
    static func scheme(_ v: String) -> ColorScheme? { v == "light" ? .light : v == "dark" ? .dark : nil }
}

private struct AppearanceScreen: View {
    let next: () -> Void
    @AppStorage("appearance") private var appearance = "system"

    var body: some View {
        ExplainerPage(symbol: "circle.lefthalf.filled", title: "Light or dark?",
                      subtitle: "Tap one to see it. You can change this any time in Settings.",
                      primary: ("Continue", next), secondary: ("Decide later", next)) {
            VStack(spacing: 10) {
                ForEach(Appearance.options, id: \.0) { o in
                    ChoiceRow(title: o.1, detail: o.2, selected: appearance == o.0) { appearance = o.0 }
                }
            }
        }
    }
}

