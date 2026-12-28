import SwiftUI

// MARK: The forest: grown-up pets you both chose to let go live here. You can visit them anytime.

/// Pixel pines over the usual meadow, drawn in the same chunky pixels as the pet's world.
struct ForestScene: View {
    var time: Double = 0
    var pixel: CGFloat = 5

    var body: some View {
        ZStack {
            PixelScene(night: false, time: time, bed: false, bowl: false, pixel: pixel)
            Canvas { ctx, size in
                let P = pixel, rows = Int(ceil(size.height / P)), cols = Int(ceil(size.width / P))
                let ground = rows - PixelScene.groundRows
                func px(_ x: Int, _ y: Int, _ c: UInt32, w: Int = 1) {
                    ctx.fill(Path(CGRect(x: CGFloat(x) * P, y: CGFloat(y) * P, width: CGFloat(w) * P + 0.3, height: P + 0.3)), with: .color(PixelPet.hex(c)))
                }
                // Back row darker and smaller, front row bigger: a little depth.
                for (frac, h, dark) in [(0.08, 14, true), (0.3, 12, true), (0.55, 15, true), (0.82, 13, true),
                                        (-0.02, 20, false), (0.2, 17, false), (0.72, 19, false), (0.97, 22, false)] {
                    let cx = Int(Double(cols) * frac), base = ground + (dark ? 0 : 2)
                    let leaf: UInt32 = dark ? 0x2E6B45 : 0x37804F, lit: UInt32 = dark ? 0x3A7D52 : 0x48995F
                    px(cx - 1, base - 3, 0x6B4A2F, w: 2); px(cx - 1, base - 2, 0x6B4A2F, w: 2); px(cx - 1, base - 1, 0x5A3D27, w: 2)
                    for r in 0..<h {   // a pine: rows widen downwards in steps
                        let half = 1 + (r % (h / 3 + 1)) / 2 + r / 4
                        px(cx - half, base - 3 - h + r, leaf, w: half * 2)
                        px(cx - half, base - 3 - h + r, lit, w: max(1, half / 2))
                    }
                }
            }
        }
    }
}

/// Plays once on whichever phone sees it happen: they wave and walk off into the trees.
struct FarewellScene: View {
    @EnvironmentObject var model: AppModel
    let pet: Pet
    let close: () -> Void
    @State private var start = Date.now
    @State private var name = ""
    @State private var note: String?
    @FocusState private var typing: Bool

    var body: some View {
        GeometryReader { g in
                TimelineView(.animation(minimumInterval: 1 / 12)) { tl in
                    let t = tl.date.timeIntervalSince(start), walk = max(0, min(1, (t - 1.6) / 3.2))
                    let f = Int(tl.date.timeIntervalSinceReferenceDate * 8)
                    ZStack(alignment: .top) {
                        ForestScene(time: tl.date.timeIntervalSinceReferenceDate, pixel: 6).ignoresSafeArea()
                        PetArt(pet, pose: t < 1.6 ? .cheer : .walk, frame: f, facing: 1)
                            .frame(width: 150, height: 150)
                            .position(x: g.size.width * (0.5 + 0.7 * walk), y: g.size.height + g.safeAreaInsets.bottom - 6 * CGFloat(PixelScene.groundRows) - 62)
                            .opacity(1 - walk * 0.6)
                        if t > 2.4 { words.transition(.opacity).padding(.top, 40) }
                    }
                    .animation(.easeOut(duration: 0.8), value: t > 2.4)
                }
        }
        .tint(.usTint)
    }

    private var words: some View {
        let s = PetRules.story(pet)
        return VStack(spacing: 12) {
            Text("Bye, \(pet.name) 🌲").font(.title.weight(.bold))
            Text("\(s.days) day\(s.days == 1 ? "" : "s") together · level \(PetRules.level(pet.xp))").font(.subheadline.weight(.semibold))
            Text("They’ll be happy among the big trees. Visit them anytime in the forest.").font(.subheadline).multilineTextAlignment(.center)
            Text("🥚 \(pet.name) left you an egg. Who’s inside is a surprise! What shall we call them?").font(.headline).multilineTextAlignment(.center).padding(.top, 4)
            TextField("Name", text: $name).font(.title3).multilineTextAlignment(.center).focused($typing).submitLabel(.done)
                .padding(12).background(Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .onSubmit { Task { await nameIt() } }
            if let note { Text(note).font(.footnote) }
            PrimaryButton("Name the egg") { Task { await nameIt() } }.frame(maxWidth: 260)
                .disabled(trimmed.isEmpty).opacity(trimmed.isEmpty ? 0.45 : 1)
            Button("Later") { close() }.font(.subheadline.weight(.semibold))
        }
        .foregroundColor(Color(white: 0.12))
        .tint(Color(white: 0.12))
        .padding(24).frame(maxWidth: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .environment(\.colorScheme, .light)   // a daytime card over a daytime forest, in dark mode too: the name field stays readable
        .padding(.horizontal, 16)
    }
}

extension FarewellScene {
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The egg may still be on its way from the other phone: give it a moment to arrive.
    private func nameIt() async {
        guard !trimmed.isEmpty else { return }
        let id = AppModel.eggID(from: pet)
        for _ in 0..<20 where !model.pets.contains(where: { $0.id == id }) { try? await Task.sleep(nanoseconds: 250_000_000) }
        if let no = await model.petDo(.rename(trimmed), id: id) { note = no; return }
        close()
    }
}

/// Everyone who lives in the forest, wandering; tap one for their story.
struct ForestScreen: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GeometryReader { g in
                    TimelineView(.animation(minimumInterval: 1 / 8)) { tl in
                        let t = tl.date.timeIntervalSinceReferenceDate
                        ZStack {
                            ForestScene(time: t, pixel: 4)
                            ForEach(Array(model.forest.enumerated()), id: \.element.id) { i, p in
                                // Each strolls back and forth at their own pace, resting at the ends.
                                let phase = t * (0.11 + 0.03 * Double(i % 3)) + Double(i) * 2.1
                                let x = 0.5 + 0.5 * sin(phase), moving = abs(cos(phase)) > 0.25
                                PetArt(p, pose: moving ? .walk : .idle, frame: Int(t * 7), facing: cos(phase) > 0 ? 1 : -1)
                                    .frame(width: 84, height: 84)
                                    .position(x: 40 + (g.size.width - 80) * x, y: g.size.height - 4 * CGFloat(PixelScene.groundRows) - 30)
                            }
                        }
                    }
                }
                .frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                Text("Your grown-up pets live here now, happy among the trees. Tap one to remember them.")
                    .font(.subheadline).foregroundColor(.usInk2)
                ForEach(model.forest.reversed()) { p in
                    NavigationLink { ForestStory(pet: p) } label: {
                        HStack(spacing: 12) {
                            PetArt(p, facing: 1).frame(width: 56, height: 56)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.system(.headline, design: .monospaced))
                                let days = PetRules.story(p).days
                                Text("Level \(PetRules.level(p.xp)) · \(days) day\(days == 1 ? "" : "s") together").font(.caption).foregroundColor(.usInk2)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(.usInk2)
                        }
                        .padding(12).background(Color.usSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("The forest 🌲").navigationBarTitleDisplayMode(.inline)
    }
}

/// One pet's life with you, from the log they left behind.
struct ForestStory: View {
    @EnvironmentObject var model: AppModel
    let pet: Pet

    var body: some View {
        let s = PetRules.story(pet), me = model.who, partner = me.partner
        let d = Date.FormatStyle(date: .abbreviated, time: .omitted)
        List {
            Section {
                VStack(spacing: 6) {
                    TimelineView(.animation(minimumInterval: 1 / 6)) { tl in
                        PetArt(pet, pose: .idle, frame: Int(tl.date.timeIntervalSinceReferenceDate * 6), facing: 1,
                               blink: Int(tl.date.timeIntervalSinceReferenceDate * 6) % 23 == 0).frame(width: 120, height: 120)
                    }
                    Text(pet.name).font(.system(.title2, design: .monospaced).weight(.heavy))
                    Text("\(pet.born.formatted(d)) – \((pet.forest ?? .now).formatted(d))").font(.caption).foregroundColor(.usInk2)
                }
                .frame(maxWidth: .infinity)
            }
            Section("Together") {
                row("calendar", "Days together", "\(s.days)")
                row("star", "Reached", "Level \(PetRules.level(pet.xp)) · \(PixelPet.Stage.of(level: PetRules.level(pet.xp)).title)")
                if let f = s.food { row("fork.knife", "Favourite food", f) }
                row("flame", "Best streak", "\(pet.best) day\(pet.best == 1 ? "" : "s")")
                row("hand.raised", "Looked after by", "You \(s.byCount[me] ?? 0) · \(partner.name) \(s.byCount[partner] ?? 0)")
            }
            Section("Memories") {
                if let f = s.first { memory("First", f) }
                if let l = s.last { memory("Last", l) }
                ForEach(Array(pet.log.prefix(30).enumerated()), id: \.offset) { _, e in
                    Text("\(e.system == true ? "" : (e.by == me ? "You " : "\(partner.name) "))\(e.text)")
                        .font(.subheadline)
                }
            }
        }
        .navigationTitle(pet.name).navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack { Label(title, systemImage: icon); Spacer(); Text(value).foregroundColor(.usInk2) }
    }
    private func memory(_ title: String, _ e: Pet.Entry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(title) · \(e.at.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundColor(.usInk2)
            Text(e.text).font(.subheadline.weight(.semibold))
        }
    }
}

/// The way in, shown under the pets (and on the adopt screen) once anyone lives there.
struct ForestLink: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if !model.forest.isEmpty {
            NavigationLink { ForestScreen() } label: {
                HStack {
                    Text("🌲 The forest").font(.system(.headline, design: .monospaced))
                    Spacer()
                    Text(model.forest.map(\.name).joined(separator: ", ")).font(.caption).foregroundColor(.usInk2).lineLimit(1)
                    Image(systemName: "chevron.right").foregroundColor(.usInk2)
                }
                .padding(16).background(Color.usSurface, in: Rectangle()).overlay(Rectangle().stroke(Color.usSep, lineWidth: 2))
            }
            .buttonStyle(.plain)
        }
    }
}

/// Once in a while, someone from the forest sends a postcard. Sundays at 11, this phone only.
enum ForestPostcard {
    @MainActor static func schedule() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["forestPostcard"])
        guard let p = AppModel.shared.forest.randomElement() else { return }
        var c = DateComponents(); c.weekday = 1; c.hour = 11
        guard let when = Calendar.current.nextDate(after: .now, matching: c, matchingPolicy: .nextTime) else { return }
        let lines = ["They found a giant mushroom and thought of you 🍄", "They say hi and miss you both 💌",
                     "They’re napping under a big pine, all cosy 🌲", "They made a friend: a very polite owl 🦉"]
        Notify.at(when, "A postcard from \(p.name) 🌲", lines.randomElement()!, id: "forestPostcard")
    }
}
