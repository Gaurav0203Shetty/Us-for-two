import SwiftUI

// MARK: Actions (shown at once; the server copy is changed in a transaction)

extension AppModel {
    static let maxPets = 4

    /// Returns why it couldn't happen, or nil.
    @discardableResult func petDo(_ a: PetAction, id: UUID) async -> String? {
        guard let i = pets.firstIndex(where: { $0.id == id }) else { return "No pet yet" }
        var p = pets[i]
        let before = PetRules.level(p.xp), by = who
        if let no = PetRules.act(&p, a, by: by) { return no }
        pets[i] = p
        if let fb = Sync.shared.backend as? FirebaseSync, let no = await fb.pet(id, { PetRules.act(&$0, a, by: by) }) { return no }
        if p.forest != nil {   // both said goodbye: off to the forest, and a slot opens for the egg they leave
            pets.removeAll { $0.id == id }
            if !forest.contains(where: { $0.id == id }) { forest.append(p) }
            Sync.shared.send(.other("pet", "\(p.name) went to live in the forest 🌲"))
            await leaveEgg(from: p)
            PetNotify.schedule(pets)
            return nil
        }
        PetNotify.schedule(pets)
        let level = PetRules.level(p.xp)
        let d = UserDefaults.standard, last = d.double(forKey: "lastPetPush")
        if level > before {
            Sync.shared.send(.other("pet", "\(p.name) reached level \(level) 🎉"))
        } else if a.isCare, a != .cuddle, Date.now.timeIntervalSince1970 - last > 1800, let what = p.log.first?.text {
            d.set(Date.now.timeIntervalSince1970, forKey: "lastPetPush")   // one "fed Mochi" a half hour, not every snack
            Sync.shared.send(.other("pet", what))
        }
        return nil
    }

    func adopt(_ p: Pet, say: String? = nil) async -> Bool {
        guard pets.count < Self.maxPets else { return false }
        if let fb = Sync.shared.backend as? FirebaseSync {
            guard await fb.adopt(p) else { return false }
            Sync.shared.send(.other("pet", say ?? "brought home \(p.name)’s egg for you both 🥚"))
        }
        if !pets.contains(where: { $0.id == p.id }) { pets.append(p) }
        PetNotify.schedule(pets)
        return true
    }
}

extension AppModel {
    /// A pet going to the forest leaves an egg: a random animal and colour, a surprise until it hatches.
    /// It gets a stand-in name; the goodbye screen asks you for the real one.
    /// Its id comes from theirs, so both phones trying at once still leave just the one egg.
    static func eggID(from p: Pet) -> UUID { var u = p.id.uuid; u.15 ^= 0x5A; return UUID(uuid: u) }

    func leaveEgg(from p: Pet) async {
        let id = Self.eggID(from: p)
        guard !(pets + forest).contains(where: { $0.id == id }) else { return }
        let used = Set((pets + forest).map(\.name))
        let species = Pet.Species.allCases.randomElement()!
        var egg = PetRules.adopt(name: AdoptScreen.names.filter { !used.contains($0) }.randomElement() ?? "Pip", species: species,
                                 colour: species.fixedColours ? 0 : Int.random(in: PixelPet.coats.indices), by: who)
        egg.id = id
        egg.log = [.init(by: who, at: .now, text: "\(p.name) left this egg behind 🌲🥚", system: true)]
        _ = await adopt(egg, say: "\(p.name) left an egg behind 🥚 Who’s inside?")
    }
}

/// Together → Pet: adopt one first, then look after it.
struct PetHome: View {
    @EnvironmentObject var model: AppModel
    @State private var seen: Set<UUID>?
    @State private var farewell: Pet?
    var body: some View {
        Group { if model.pets.isEmpty { AdoptScreen() } else { PetScreen() } }
            // Whichever phone is looking when they leave gets to wave goodbye.
            .onAppear {
                seen = Set(model.forest.map(\.id))
                #if DEBUG   // UI tests: skip the months it takes to grow up
                if ProcessInfo.processInfo.arguments.contains("-grownPet"), let i = model.pets.indices.first, model.pets[i].egg == nil {
                    model.pets[i].xp = max(model.pets[i].xp, PetRules.xpFor(PetRules.forestLevel))
                }
                #endif
            }
            .onChange(of: model.forest) { f in
                if let s = seen, let gone = f.last(where: { !s.contains($0.id) }) { farewell = gone }
                seen = Set(f.map(\.id))
            }
            .fullScreenCover(item: $farewell) { FarewellScene(pet: $0) { farewell = nil } }
    }
}

// MARK: Adopt: pick who they'll grow into; they arrive as an egg

struct AdoptScreen: View {
    @EnvironmentObject var model: AppModel
    var onAdopted: ((UUID) -> Void)?
    @State private var species = Pet.Species.cat
    @State private var colour = 0
    @State private var name = ""
    @State private var busy = false
    static let names = ["Mochi", "Biscuit", "Momo", "Chai", "Pretzel", "Pixel", "Dumpling", "Ladoo"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(model.pets.isEmpty ? "Adopt a pet together" : "Adopt another pet").font(.screenTitle)
                Text("They arrive as an egg. Keep it warm together until it hatches, then feed, play and cuddle them from both phones and watch them grow up.")
                    .foregroundColor(.usInk2)
                TimelineView(.animation(minimumInterval: 1 / 6)) { tl in
                    let f = Int(tl.date.timeIntervalSinceReferenceDate * 6)
                    ZStack(alignment: .bottom) {
                        PixelScene(night: false, time: tl.date.timeIntervalSinceReferenceDate, bed: false, bowl: false, pixel: 4)
                        PetArt(species: species, colour: colour, stage: .adult, mood: .happy, pose: .walk, frame: f, facing: 1,
                               blink: f % 23 == 0).frame(width: 128, height: 128).padding(.bottom, 4 * CGFloat(PixelScene.groundRows - 1))
                    }
                    .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    ForEach(Pet.Species.allCases) { s in
                        Button { withAnimation(.spring(response: 0.3)) { species = s } } label: {
                            VStack(spacing: 2) {
                                PetArt(species: s, colour: colour, stage: .kid, mood: .happy, facing: 1).frame(width: 62, height: 62)
                                Text(s.title).font(.system(.caption, design: .monospaced).weight(.bold))
                            }
                            .padding(.vertical, 8).frame(maxWidth: .infinity)
                            .background(species == s ? Color.usTint.opacity(0.14) : Color.usSurface, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(species == s ? Color.usTint : Color.usSep, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(s.title)
                        .accessibilityAddTraits(species == s ? .isSelected : [])
                    }
                }
                if !species.fixedColours {
                    HStack(spacing: 10) {
                        ForEach(PixelPet.coats.indices, id: \.self) { i in
                            Button { colour = i } label: {
                                Rectangle().fill(PixelPet.hex(PixelPet.coats[i].body)).frame(width: 30, height: 30)
                                    .overlay(Rectangle().stroke(colour == i ? Color.usInk : Color.usSep, lineWidth: colour == i ? 3 : 1))
                            }
                            .accessibilityLabel(PixelPet.coats[i].name)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Name", text: $name).font(.title3)
                        .padding(14).background(Color.usSurface, in: RoundedRectangle(cornerRadius: Radius.field))
                        .submitLabel(.done)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { ForEach(Self.names, id: \.self) { n in Button { name = n } label: { Text(n).chip(selected: name == n) } } }
                            .padding(.horizontal, 24)
                    }
                    .padding(.horizontal, -24)   // runs to the screen edge so the next name peeks in: it scrolls
                }
                PrimaryButton(busy ? "Adopting…" : "Adopt \(trimmed.isEmpty ? "them" : trimmed)") { Task { await adopt() } }
                    .disabled(trimmed.isEmpty || busy).opacity(trimmed.isEmpty ? 0.45 : 1)
                ForestLink()
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("Pets").navigationBarTitleDisplayMode(.inline)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func adopt() async {
        busy = true; defer { busy = false }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let p = PetRules.adopt(name: String(trimmed.prefix(20)), species: species, colour: species.fixedColours ? 0 : colour, by: model.who)
        if await model.adopt(p) { onAdopted?(p.id) }
    }
}

// MARK: The pet's brain: where it is and what it's doing, moment to moment (local only; the shared state is Pet)

final class PetBrain {
    enum Mode { case idle, walk, sit }
    private(set) var x: CGFloat
    init(x: CGFloat) { self.x = x; target = x }
    private(set) var facing = 1
    private var mode = Mode.idle
    private var target: CGFloat
    private var until = Date.now
    private var last = Date.now
    private var cheerAt: Date?
    private var eatUntil: Date?
    private var goTo: CGFloat?
    static let bed: CGFloat = 0.18, bowl: CGFloat = 0.74

    func cheer() { cheerAt = .now }
    func eat() { eatUntil = .now.addingTimeInterval(4.5) }
    func walk(to x: CGFloat) { goTo = min(max(x, 0.1), 0.9) }

    /// Moves the pet on and says how to draw it: position (0…1 across), hop height in sprite pixels, pose, facing.
    /// `near`: where the closest other pet stands, so they don't settle on top of each other.
    func tick(_ now: Date, _ pet: Pet, near: CGFloat? = nil) -> (x: CGFloat, hop: CGFloat, pose: PixelPet.Pose, facing: Int) {
        let dt = CGFloat(min(0.25, max(0, now.timeIntervalSince(last)))); last = now
        let mood = PetRules.mood(pet)
        if pet.egg != nil { return (x, 0, .idle, 1) }
        let slow: CGFloat = [.hungry, .tired, .bored].contains(mood) ? 0.06 : 0.11
        func step(to t: CGFloat) -> Bool {
            let d = t - x
            if abs(d) < 0.01 { return true }
            facing = d > 0 ? 1 : -1
            x += max(-slow * dt * 1.6, min(slow * dt * 1.6, d))
            return false
        }
        if let c = cheerAt {
            let p = now.timeIntervalSince(c) / 0.8
            if p < 1 { return (x, CGFloat(sin(p * .pi)) * 9, .cheer, facing) }
            cheerAt = nil
        }
        if mood == .sleeping { return step(to: Self.bed) ? (x, 0, .sleep, facing) : (x, 0, .walk, facing) }
        if let e = eatUntil {
            if now > e { eatUntil = nil } else { if step(to: Self.bowl - 0.08) { facing = 1; return (x, 0, .eat, 1) }; return (x, 0, .walk, facing) }
        }
        if let g = goTo {
            if step(to: g) { goTo = nil; mode = .idle; until = now.addingTimeInterval(2) } else { return (x, 0, .walk, facing) }
        }
        if now > until {
            let sad = [.hungry, .tired, .bored, .dirty].contains(mood)
            switch Int.random(in: 0..<10) {
            case 0..<4: mode = .walk; target = .random(in: 0.12...0.88)
            case 4..<6 where !sad: mode = .idle
            default: mode = sad ? .sit : (Bool.random() ? .sit : .idle)
            }
            until = now.addingTimeInterval(.random(in: 2...5))
        }
        // Standing on another pet: shuffle over. Only one of a pair moves (the one on the left goes left).
        if mode != .walk, let n = near, abs(n - x) < 0.14, x <= n {
            mode = .walk; target = x - 0.2 < 0.12 ? min(0.88, n + 0.2) : x - 0.2
        }
        switch mode {
        case .walk:
            if step(to: target) { mode = .idle; until = now.addingTimeInterval(.random(in: 1.5...3.5)) }
            return (x, 0, mode == .walk ? .walk : .idle, facing)
        case .sit: return (x, 0, .sit, facing)
        case .idle: return (x, 0, .idle, facing)
        }
    }
}

/// Little pixel sprites for hearts, bubbles and sparkles.
enum PixelBits {
    static let heart = [".r.r.", "rrrrr", "rrrrr", ".rrr.", "..r.."]
    static let bubble = [".www.", "w...w", "w...w", ".www."]
    static let spark = ["..y..", ".yyy.", "yyyyy", ".yyy.", "..y.."]
    static let zed = ["www", "..w", ".w.", "w..", "www"]
    static func draw(_ ctx: inout GraphicsContext, _ rows: [String], at p: CGPoint, cell: CGFloat, opacity: Double = 1, tint: Color? = nil) {
        let key: [Character: Color] = ["r": PixelPet.hex(0xE2394A), "w": .white, "y": PixelPet.hex(0xF7C948), "p": PixelPet.hex(0xF28CAB), "b": PixelPet.hex(0x3E6FD8), "g": PixelPet.hex(0x5BBF6A)]
        for (j, row) in rows.enumerated() { for (i, ch) in row.enumerated() {
            guard let c = tint ?? key[ch], ch != "." else { continue }
            ctx.fill(Path(CGRect(x: p.x + CGFloat(i) * cell, y: p.y + CGFloat(j) * cell, width: cell, height: cell)), with: .color(c.opacity(opacity)))
        } }
    }
}

private struct Floaty: Identifiable {
    let id = UUID()
    let kind: [String]
    let colour: Color?
    let x: CGFloat           // in world points
    let y: CGFloat
    let born = Date.now
    var life: Double = 1.6
    var fall = false
}

/// One brain per pet, kept across redraws; new pets start somewhere along the ground.
final class Brains {
    private var map: [UUID: PetBrain] = [:]
    func of(_ p: Pet, index: Int) -> PetBrain {
        if let b = map[p.id] { return b }
        let b = PetBrain(x: [0.5, 0.3, 0.68, 0.42][index % 4])
        map[p.id] = b
        return b
    }
}

// MARK: Pet screen

struct PetScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var brains = Brains()
    @State private var selected: UUID?
    @State private var known: [UUID: Known] = [:]
    @State private var floaties: [Floaty] = []
    @State private var said: String?
    @State private var sheet: Sheet?
    @State private var playing = false
    @State private var renaming = false
    @State private var lettingGo = false
    @State private var newName = ""
    @State private var banner: String?
    @State private var flash = false
    @State private var bowlFull = false
    @State private var stroke = 0
    enum Sheet: Identifiable { case food, wardrobe, about, adopt; var id: Self { self } }
    struct Known: Equatable { var level: Int; var egg: Bool }

    /// The pet the cards below are about: the one you tapped, or the first.
    private var currentID: UUID? { model.pets.contains { $0.id == selected } ? selected : model.pets.first?.id }

    var body: some View {
        if !model.pets.isEmpty {
            TimelineView(.periodic(from: .now, by: 30)) { tl in
                let all = model.pets.map { PetRules.advance($0, to: tl.date) }
                content(all, all.first { $0.id == currentID } ?? all[0])
            }
            .onAppear { known = Dictionary(uniqueKeysWithValues: model.pets.map { ($0.id, Known(level: PetRules.level($0.xp), egg: $0.egg != nil)) }) }
            .onChange(of: model.pets) { pets in celebrateChanges(pets) }
        }
    }

    /// Hatching, growing up and levelling up get their moment, whichever phone caused them.
    private func celebrateChanges(_ pets: [Pet]) {
        for p in pets {
            let now = Known(level: PetRules.level(p.xp), egg: p.egg != nil)
            defer { known[p.id] = now }
            guard let was = known[p.id] else { if !known.isEmpty { selected = p.id }; continue }   // a new egg: show it
            if was.egg && !now.egg { selected = p.id; hatch(p); continue }
            let st = PixelPet.Stage.of(level: now.level)
            if st != PixelPet.Stage.of(level: was.level) { celebrate(p, "\(p.name) grew up! Now a \(st.title.lowercased()) ✨") }
            else if now.level > was.level { celebrate(p, "\(p.name) reached level \(now.level)! 🎉") }
        }
    }

    private func content(_ all: [Pet], _ p: Pet) -> some View {
        let me = model.who, partner = me.partner
        return ScrollView {
            VStack(spacing: 16) {
                world(all, p)
                petPicker(all, p)
                if PetRules.forestReady(p) { forestCard(p, me, partner) }
                if p.egg != nil { eggCard(p, me, partner) } else {
                    stats(p)
                    actions(p)
                    together(p, me, partner)
                }
                activity(p, me)
                ForestLink()
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle(all.count == 1 ? p.name : "Pets").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button { newName = p.name; renaming = true } label: { Label("Rename \(p.name)", systemImage: "pencil") }
                if all.count < AppModel.maxPets { Button { sheet = .adopt } label: { Label("Adopt another pet", systemImage: "plus") } }
                Button { sheet = .about } label: { Label("How it works", systemImage: "questionmark.circle") }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("Pet options").foregroundColor(.usTint)
        }
        .alert("Let \(p.name) go to the forest?", isPresented: $lettingGo) {
            Button("Not yet", role: .cancel) {}
            Button("Let them go") { act(.farewell(alone: !Sync.isConfigured)) }
        } message: {
            Text(Sync.isConfigured && !(p.bye ?? []).contains(partner.rawValue)
                 ? "They’ll go once \(partner.name) says goodbye too. You can change your mind until then."
                 : "They’ll walk off to live among the big trees and leave you an egg. You can visit them anytime.")
        }
        .alert("Rename \(p.name)", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { act(.rename(newName)) }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .food: FoodSheet(pet: p) { feed($0) }
            case .wardrobe: WardrobeSheet(pet: p) { act(.wear($0)) }
            case .about: PetAbout(name: p.name)
            case .adopt:
                NavigationStack {
                    AdoptScreen { id in selected = id; sheet = nil }
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { sheet = nil } } }
                }
                .tint(.usTint)
            }
        }
        .fullScreenCover(isPresented: $playing) {
            FetchGame(pet: p) { score in
                playing = false
                if score > 0 { act(.play(score), say: score > 12 ? "WHEEE! Best game ever 🤩" : "Again! Again! 🎾") { brains.of(p, index: 0).cheer() } }
            }
        }
    }

    /// Who's who: tap one to look after them; + to adopt another (up to four).
    private func petPicker(_ all: [Pet], _ p: Pet) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(all) { q in
                    Button { withAnimation(.spring(response: 0.3)) { selected = q.id } } label: {
                        HStack(spacing: 6) {
                            PetArt(q, facing: 1).frame(width: 34, height: 34)
                            Text(q.name).font(.system(.subheadline, design: .monospaced).weight(.bold)).lineLimit(1)
                            if PetRules.needsCare(q) { Rectangle().fill(Color.usCancel).frame(width: 6, height: 6) }
                        }
                        .padding(.leading, 4).padding(.trailing, 10).frame(height: 44)
                        .background(q.id == p.id ? Color.usTint.opacity(0.15) : Color.usSurface, in: Rectangle())
                        .overlay(Rectangle().stroke(q.id == p.id ? Color.usTint : Color.usSep, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show \(q.name)")
                    .accessibilityAddTraits(q.id == p.id ? .isSelected : [])
                }
                if all.count < AppModel.maxPets {
                    Button { sheet = .adopt } label: {
                        Label("Adopt", systemImage: "plus").font(.system(.subheadline, design: .monospaced).weight(.bold))
                            .padding(.horizontal, 12).frame(height: 44)
                            .background(Color.usSurface, in: Rectangle()).overlay(Rectangle().stroke(Color.usSep, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Adopt another pet")
                }
            }
            .padding(.vertical, 2).padding(.horizontal, 2)
        }
    }

    // MARK: The world: everyone wanders it together

    private func world(_ all: [Pet], _ current: Pet) -> some View {
        let hour = Calendar.current.component(.hour, from: .now)
        let night = hour < 7 || hour >= 20 || PetRules.mood(current) == .sleeping
        let P: CGFloat = 5
        return GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1 / 12)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let groundY = geo.size.height - CGFloat(PixelScene.groundRows) * P
                let spriteSize = CGFloat(PixelPet.n) * P
                let xs = all.enumerated().map { i, p in brains.of(p, index: i).x }
                let states = all.enumerated().map { i, p in
                    (p, brains.of(p, index: i).tick(tl.date, p, near: xs.enumerated().filter { $0.offset != i }.map(\.element).min { abs($0 - xs[i]) < abs($1 - xs[i]) }))
                }
                let here = Dictionary(uniqueKeysWithValues: states.map { ($0.0.id, $0.1.x * geo.size.width) })
                let curX = here[current.id] ?? geo.size.width / 2
                ZStack(alignment: .topLeading) {
                    PixelScene(night: night, time: t, bed: all.contains { $0.egg == nil }, bowl: all.contains { $0.egg == nil }, bowlFull: bowlFull,
                               nests: all.filter { $0.egg != nil }.compactMap { here[$0.id].map { $0 / geo.size.width } }, pixel: P)
                    ForEach(states.sorted { $0.0.id == current.id ? false : $1.0.id == current.id ? true : $0.1.x < $1.1.x }, id: \.0.id) { p, st in
                        let frame = st.pose == .walk ? Int(t * 7) : p.egg != nil ? (Int(t) % 3 == 0 ? Int(t * 8) : 0) : Int(t * 2.5)
                        let blink = (t + Double(p.id.uuid.0) / 40).truncatingRemainder(dividingBy: 3.9) < 0.14
                        PetArt(p, pose: st.pose, frame: frame, facing: st.facing, blink: blink)
                            .frame(width: spriteSize, height: spriteSize)
                            .position(x: st.x * geo.size.width, y: groundY - spriteSize / 2 + P - st.hop * P)
                    }
                    if all.count > 1 {   // a little pixel arrow over the one you're looking after
                        Canvas { ctx, _ in PixelBits.draw(&ctx, ["yyyyy", ".yyy.", "..y.."], at: CGPoint(x: curX - 2.5 * P * 0.8, y: groundY - spriteSize * 0.78), cell: P * 0.8) }
                            .allowsHitTesting(false)
                    }
                    Canvas { ctx, _ in   // z's, hearts, bubbles, sparkles
                        for (p, st) in states where PetRules.mood(p) == .sleeping {
                            let x = st.x * geo.size.width
                            for i in 0..<3 {
                                let a = (t / 2.2 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                                PixelBits.draw(&ctx, PixelBits.zed, at: CGPoint(x: x + 30 + CGFloat(a) * 24, y: groundY - 70 - CGFloat(a) * 50),
                                               cell: P * (0.6 + CGFloat(i) * 0.2), opacity: 1 - a)
                            }
                        }
                        for f in floaties {
                            let a = min(1, tl.date.timeIntervalSince(f.born) / f.life)
                            let y = f.fall ? f.y + CGFloat(a) * 220 : f.y - CGFloat(a) * 110
                            PixelBits.draw(&ctx, f.kind, at: CGPoint(x: f.x + CGFloat(sin(a * 7 + f.x)) * 8, y: y), cell: P * 0.8, opacity: 1 - a * a, tint: f.colour)
                        }
                    }
                    .allowsHitTesting(false)
                    bubble(said ?? PetRules.line(current, me: model.who))
                        .position(x: min(max(curX, 110), geo.size.width - 110), y: 56)
                    hud(current)
                    if let banner {
                        Text(banner).font(.system(.headline, design: .monospaced).weight(.heavy)).foregroundColor(.white)
                            .multilineTextAlignment(.center).padding(.horizontal, 14).padding(.vertical, 10)
                            .frame(maxWidth: geo.size.width - 40)
                            .background(PixelPet.hex(0x2A1E2C).opacity(0.85), in: Rectangle())
                            .overlay(Rectangle().stroke(PixelPet.hex(0xF7C948), lineWidth: 3))
                            .position(x: geo.size.width / 2, y: geo.size.height * 0.42)
                            .transition(.scale.combined(with: .opacity))
                    }
                    if flash { Color.white.opacity(0.9) }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        guard let (p, x) = nearest(v.location, all, here, groundY, spriteSize), p.egg == nil else { return }
                        stroke += 1
                        if stroke % 7 == 6 { heart(x, v.location.y - 20); UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6) }
                    }
                    .onEnded { v in
                        defer { stroke = 0 }
                        if let (p, x) = nearest(v.location, all, here, groundY, spriteSize) {
                            selected = p.id
                            if p.egg != nil { warm(p) } else { pat(p, stroked: stroke > 10, at: CGPoint(x: x, y: v.location.y)) }
                        } else if hypot(v.translation.width, v.translation.height) < 10, current.egg == nil {
                            brains.of(current, index: 0).walk(to: v.location.x / geo.size.width)
                        }
                    })
                .overlay(   // for VoiceOver and UI tests: each pet (or egg) as one tappable element where it stands
                    ZStack {
                        ForEach(states, id: \.0.id) { p, st in
                            Color.clear.frame(width: spriteSize * 0.5, height: spriteSize * 0.5)
                                .position(x: st.x * geo.size.width, y: groundY - spriteSize * 0.25)
                                .accessibilityElement()
                                .accessibilityLabel(p.egg != nil ? "\(p.name)’s egg" : "\(p.name), \(PetRules.moodWord(PetRules.mood(p)))")
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { selected = p.id; p.egg != nil ? warm(p) : pat(p, stroked: false, at: CGPoint(x: st.x * geo.size.width, y: groundY - 60)) }
                        }
                    }
                )
            }
        }
        .frame(height: 330)
        .clipShape(Rectangle())
        .overlay(Rectangle().stroke(PixelPet.hex(0x2A1E2C), lineWidth: 3))
    }

    /// The pet under a finger, if any (the one standing closest).
    private func nearest(_ pt: CGPoint, _ all: [Pet], _ here: [UUID: CGFloat], _ groundY: CGFloat, _ size: CGFloat) -> (Pet, CGFloat)? {
        guard pt.y > groundY - size * 0.75 else { return nil }
        return all.compactMap { p in here[p.id].map { (p, $0) } }
            .filter { abs($0.1 - pt.x) < size * 0.32 }
            .min { abs($0.1 - pt.x) < abs($1.1 - pt.x) }
    }

    private func hud(_ p: Pet) -> some View {
        let level = PetRules.level(p.xp), stage = PixelPet.Stage.of(level: level)
        return HStack(spacing: 6) {
            chip(p.egg != nil ? "EGG" : "LV \(level) · \(stage.title.uppercased())")
            if p.egg == nil {
                HStack(spacing: 2) {
                    ForEach(0..<10, id: \.self) { i in
                        Rectangle().fill(Double(i) < PetRules.progress(p.xp) * 10 ? PixelPet.hex(0xF7C948) : Color.black.opacity(0.25)).frame(width: 6, height: 10)
                    }
                }
                .padding(4).background(Color.black.opacity(0.25))
                .accessibilityLabel("Experience \(Int(PetRules.progress(p.xp) * 100)) percent to level \(level + 1)")
            }
            Spacer()
            chip(PetRules.moodWord(PetRules.mood(p)).uppercased())
        }
        .padding(10)
    }

    private func chip(_ t: String) -> some View {
        Text(t).font(.system(size: 11, weight: .heavy, design: .monospaced)).foregroundColor(.white)
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(PixelPet.hex(0x2A1E2C).opacity(0.75), in: Rectangle())
    }

    private func bubble(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundColor(PixelPet.hex(0x2A1E2C))
            .multilineTextAlignment(.center).lineLimit(3)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Color.white, in: Rectangle())
            .overlay(Rectangle().stroke(PixelPet.hex(0x2A1E2C), lineWidth: 2.5))
            .frame(maxWidth: 210)
            .id(text)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: text)
    }

    // MARK: Egg

    /// All grown up: you both choose if and when they go to live in the forest. Nothing happens by itself.
    private func forestCard(_ p: Pet, _ me: Person, _ partner: Person) -> some View {
        let b = p.bye ?? [], mine = b.contains(me.rawValue), theirs = b.contains(partner.rawValue)
        return VStack(alignment: .leading, spacing: 10) {
            Text("🌲 \(p.name) is ready for the forest").font(.system(.headline, design: .monospaced))
            Text(mine ? "You said goodbye. \(p.name) goes once \(partner.name) does too."
                 : theirs ? "\(partner.name) is ready to let \(p.name) go. Whenever you are."
                 : "They’re all grown up. Whenever you both feel ready, let them go live among the big trees. They’ll leave you an egg, and you can visit them anytime. Or keep playing as long as you like.")
                .font(.subheadline).foregroundColor(.usInk2)
            if mine {
                Button { act(.stay) } label: {
                    Text("Not yet").font(.system(.headline, design: .monospaced)).foregroundColor(.usTint)
                        .frame(maxWidth: .infinity).frame(height: 46).overlay(Rectangle().stroke(Color.usTint, lineWidth: 2))
                }
            } else {
                Button { lettingGo = true } label: {
                    Text("Let \(p.name) go").font(.system(.headline, design: .monospaced)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).frame(height: 46).background(PixelPet.hex(0x37804F), in: Rectangle())
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.usSurface, in: Rectangle())
        .overlay(Rectangle().stroke(PixelPet.hex(0x37804F), lineWidth: 2))
    }

    private func eggCard(_ p: Pet, _ me: Person, _ partner: Person) -> some View {
        let e = p.egg ?? [:]
        return VStack(alignment: .leading, spacing: 12) {
            Text("Hatch \(p.name) together").font(.system(.headline, design: .monospaced))
            Text("Tap the egg to keep it warm. It hatches once you’ve each warmed it \(PetRules.hatchTaps) times.").font(.subheadline).foregroundColor(.usInk2)
            pips("You", e[me.rawValue, default: 0], me)
            pips(partner.name, Sync.isConfigured ? e[partner.rawValue, default: 0] : PetRules.hatchTaps, partner)
            Button { warm(p) } label: {
                Text("🤲 Warm the egg").font(.system(.headline, design: .monospaced)).foregroundColor(.usOnTint)
                    .frame(maxWidth: .infinity).frame(height: 50).background(Color.usTint, in: Rectangle())
            }
            .accessibilityLabel("Warm the egg")
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.usSurface, in: Rectangle())
        .overlay(Rectangle().stroke(Color.usSep, lineWidth: 2))
    }

    private func pips(_ name: String, _ n: Int, _ who: Person) -> some View {
        HStack(spacing: 6) {
            Text(name).font(.system(.subheadline, design: .monospaced).weight(.bold)).frame(width: 110, alignment: .leading)
            ForEach(0..<PetRules.hatchTaps, id: \.self) { i in
                Rectangle().fill(i < n ? who.color : Color.usFill).frame(width: 22, height: 14).overlay(Rectangle().stroke(Color.usSep))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) warmed it \(min(n, PetRules.hatchTaps)) of \(PetRules.hatchTaps)")
    }

    // MARK: Numbers

    private func stats(_ p: Pet) -> some View {
        let level = PetRules.level(p.xp), stage = PixelPet.Stage.of(level: level)
        return VStack(spacing: 10) {
            bar("🍖", "FOOD", p.food)
            bar("🎾", "FUN", p.fun)
            bar("⚡️", "ENERGY", p.energy)
            bar("🫧", "CLEAN", p.clean)
            if let next = stage.next {
                Text("Grows into a \(next.title.lowercased()) at level \(next.fromLevel)").font(.system(.caption, design: .monospaced)).foregroundColor(.usInk2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("All grown up 💛").font(.system(.caption, design: .monospaced)).foregroundColor(.usInk2).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .background(Color.usSurface, in: Rectangle())
        .overlay(Rectangle().stroke(Color.usSep, lineWidth: 2))
    }

    private func bar(_ icon: String, _ name: String, _ v: Double) -> some View {
        HStack(spacing: 8) {
            Text(icon).frame(width: 24)
            Text(name).font(.system(.caption, design: .monospaced).weight(.heavy)).frame(width: 58, alignment: .leading)
            HStack(spacing: 2) {
                ForEach(0..<12, id: \.self) { i in
                    Rectangle().fill(Double(i) < (v / 100 * 12).rounded(.up) ? (v < 25 ? Color.usCancel : v < 50 ? Color.usDelay : Color.usLive) : Color.usFill)
                        .frame(height: 12)
                }
            }
            Text("\(Int(v.rounded()))").font(.system(.footnote, design: .monospaced)).foregroundColor(.usInk2).frame(width: 30, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name.capitalized) \(Int(v.rounded())) percent")
    }

    // MARK: Actions

    private func actions(_ p: Pet) -> some View {
        let asleep = p.asleep != nil
        return HStack(spacing: 8) {
            action("🍖", "Feed") { sheet = .food }
            action("🎾", "Play") { if let no = refusal(p, .play(0)) { say(no) } else { playing = true } }
            action("🫧", "Bath") { bath(p) }
            action(asleep ? "☀️" : "🌙", asleep ? "Wake up" : "Sleep") {
                act(asleep ? .wake : .sleep, say: asleep ? "Five more minutes… 😪" : "Night night 🌙")
            }
            action("👗", "Wardrobe") { sheet = .wardrobe }
        }
    }

    private func action(_ icon: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button { UIImpactFeedbackGenerator(style: .light).impactOccurred(); run() } label: {
            VStack(spacing: 5) {
                Text(icon).font(.system(size: 26)).frame(maxWidth: .infinity).frame(height: 54)
                    .background(Color.usSurface, in: Rectangle())
                    .overlay(Rectangle().stroke(Color.usSep, lineWidth: 2))
                Text(title.uppercased()).font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(.usInk2).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    // MARK: Together streak, activity

    private func together(_ p: Pet, _ me: Person, _ partner: Person) -> some View {
        let today = PetRules.day(.now), s = PetRules.streak(p)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🔥 \(s) DAY\(s == 1 ? "" : "S") TOGETHER").font(.system(.headline, design: .monospaced))
                Spacer()
                Text("BEST \(p.best)").font(.system(.footnote, design: .monospaced)).foregroundColor(.usInk2)
            }
            HStack(spacing: 16) {
                tick("You", p.cared[me.rawValue] == today, me)
                tick(partner.name, p.cared[partner.rawValue] == today, partner)
            }
            Text(p.cared[me.rawValue] == today && p.cared[partner.rawValue] == today
                 ? "You both looked after \(p.name) today. Bonus xp ✨"
                 : "When you both care for \(p.name) on the same day, your streak grows and they get bonus xp.")
                .font(.footnote).foregroundColor(.usInk2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.usSurface, in: Rectangle())
        .overlay(Rectangle().stroke(Color.usSep, lineWidth: 2))
    }

    private func tick(_ name: String, _ done: Bool, _ who: Person) -> some View {
        Label(name, systemImage: done ? "checkmark.square.fill" : "square").font(.subheadline.weight(.semibold))
            .foregroundColor(done ? who.ink : .usInk3)
            .accessibilityLabel("\(name) \(done ? "cared today" : "not yet today")")
    }

    private func activity(_ p: Pet, _ me: Person) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LATELY").font(.system(.headline, design: .monospaced))
            ForEach(Array(p.log.prefix(15).enumerated()), id: \.offset) { _, e in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Rectangle().fill(e.system == true ? Color.usTint : e.by.color).frame(width: 7, height: 7)
                    (e.system == true ? Text(e.text).fontWeight(.semibold) : Text("\(e.by == me ? "You" : e.by.name) \(e.text)"))
                        .font(.subheadline)
                    Spacer()
                    Text(e.at.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))).font(.caption).foregroundColor(.usInk3)
                }
            }
            Text("\(PetRules.foods.count) foods, \(PetRules.wearables.count) outfits and 4 stages to grow through")
                .font(.system(.caption, design: .monospaced)).foregroundColor(.usInk3).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.usSurface, in: Rectangle())
        .overlay(Rectangle().stroke(Color.usSep, lineWidth: 2))
    }

    // MARK: Doing things

    private func refusal(_ p: Pet, _ a: PetAction) -> String? { var c = p; return PetRules.act(&c, a, by: model.who) }

    private func brain(_ p: Pet) -> PetBrain { brains.of(p, index: model.pets.firstIndex { $0.id == p.id } ?? 0) }

    private func act(_ a: PetAction, on id: UUID? = nil, say line: String? = nil, then: (() -> Void)? = nil) {
        guard let id = id ?? currentID else { return }
        Task {
            if let no = await model.petDo(a, id: id) { say(no); return }
            if let line { say(line) }
            then?()
            if a != .cuddle { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
    }

    private func warm(_ p: Pet) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        heart(UIScreen.main.bounds.width * brain(p).x - 30, 200)
        act(.warm(alone: !Sync.isConfigured), on: p.id, say: ["*wobble* 🥚", "So warm… 🥰", "*crack* !"].randomElement())
    }

    private func hatch(_ p: Pet) {
        withAnimation(.easeOut(duration: 0.15)) { flash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { withAnimation(.easeIn(duration: 0.6)) { flash = false } }
        celebrate(p, "\(p.name) hatched! 🐣")
    }

    private func pat(_ p: Pet, stroked: Bool, at pt: CGPoint) {
        if p.asleep == nil { brain(p).cheer() }
        heart(pt.x, pt.y - 30)
        act(.cuddle, on: p.id, say: p.asleep != nil ? "Mmm… 💤" : stroked ? "Purrrrfect 🥰" : ["Hehe! 💕", "Again!", "I love you!"].randomElement())
    }

    private func feed(_ emoji: String) {
        guard let id = currentID, let p = model.pets.first(where: { $0.id == id }) else { return }
        if let no = refusal(PetRules.advance(p, to: .now), .feed(emoji)) { return say(no) }
        bowlFull = true
        brain(p).eat()
        say("\(emoji)!! My favourite!")
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            act(.feed(emoji), on: id, say: ["Yum! \(emoji)", "Nom nom nom \(emoji)", "So full and happy \(emoji)"].randomElement())
            for i in 0..<3 { try? await Task.sleep(for: .milliseconds(180)); heart(UIScreen.main.bounds.width * PetBrain.bowl - 20 + CGFloat(i * 14), 220) }
            bowlFull = false
        }
    }

    private func bath(_ p: Pet) {
        if let no = refusal(p, .bath) { return say(no) }
        let x0 = UIScreen.main.bounds.width * brain(p).x
        for i in 0..<12 {
            floaties.append(Floaty(kind: PixelBits.bubble, colour: nil, x: x0 - 70 + CGFloat((i * 37) % 140), y: CGFloat(230 + (i * 23) % 60), life: 1.3 + Double(i % 3) * 0.3))
        }
        act(.bath, on: p.id, say: "Grr… but I do smell nice ✨")
    }

    private func heart(_ x: CGFloat, _ y: CGFloat) {
        floaties.removeAll { Date.now.timeIntervalSince($0.born) > $0.life }
        floaties.append(Floaty(kind: PixelBits.heart, colour: nil, x: x, y: y))
    }

    private func confetti() {
        let colours: [UInt32] = [0xE2394A, 0xF7C948, 0x3E6FD8, 0x5BBF6A, 0xF28CAB]
        for i in 0..<30 {
            floaties.append(Floaty(kind: i % 4 == 0 ? PixelBits.spark : ["xx", "xx"], colour: i % 4 == 0 ? nil : PixelPet.hex(colours[i % 5]),
                                   x: CGFloat((i * 47) % 360), y: CGFloat(-20 - (i * 13) % 60), life: 2.4, fall: true))
        }
    }

    private func celebrate(_ p: Pet, _ text: String) {
        confetti()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { banner = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { brain(p).cheer() }
        Task { try? await Task.sleep(for: .seconds(3)); withAnimation { if banner == text { banner = nil } } }
    }

    private func say(_ text: String) {
        said = text
        Task { try? await Task.sleep(for: .seconds(3)); if said == text { said = nil } }
    }
}

// MARK: Sheets

private struct FoodSheet: View {
    let pet: Pet
    let feed: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let level = PetRules.level(pet.xp)
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(PetRules.foods, id: \.emoji) { f in
                        let open = level >= f.level
                        Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { feed(f.emoji) } } label: {
                            VStack(spacing: 6) {
                                Text(f.emoji).font(.system(size: 40)).grayscale(open ? 0 : 1).opacity(open ? 1 : 0.4)
                                Text(f.name).font(.caption.weight(.semibold))
                                Text(open ? "+\(Int(f.food)) food" : "Level \(f.level)").font(.caption2).foregroundColor(.usInk2)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(Color.usSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(!open)
                        .accessibilityLabel(open ? "Feed \(f.name)" : "\(f.name), unlocks at level \(f.level)")
                    }
                }
                .padding(16)
            }
            .background(Color.usBg)
            .navigationTitle("Feed \(pet.name)").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.large])
        .tint(.usTint)
    }
}

private struct WardrobeSheet: View {
    let pet: Pet
    let wear: (String?) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let level = PetRules.level(pet.xp)
        NavigationStack {
            ScrollView {
                PetArt(pet, pose: .cheer).frame(width: 150, height: 150).padding(.top, 8)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    item("🚫", "Nothing", open: true, on: pet.wear == nil) { wear(nil) }
                    ForEach(PetRules.wearables, id: \.id) { w in
                        item(w.emoji, level >= w.level ? w.name : "Level \(w.level)", open: level >= w.level, on: pet.wear == w.id) { wear(w.id) }
                    }
                }
                .padding(16)
            }
            .background(Color.usBg)
            .navigationTitle("Wardrobe").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.large])
        .tint(.usTint)
    }

    private func item(_ e: String, _ title: String, open: Bool, on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) {
                Text(e).font(.system(size: 36)).grayscale(open ? 0 : 1).opacity(open ? 1 : 0.4)
                Text(title).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 12)
            .background(on ? Color.usTint.opacity(0.14) : Color.usSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? Color.usTint : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(!open)
        .accessibilityLabel(title)
    }
}

private struct PetAbout: View {
    let name: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Text("\(name) belongs to both of you. Whatever one of you does shows up on the other’s phone right away.")
                Label("Food, fun, energy and clean slowly drop. A full tummy lasts about a day.", systemImage: "chart.bar")
                Label("Tap or stroke \(name) to cuddle. Play is fetch: flick the toy, bounce it off the walls for trick points.", systemImage: "hand.tap")
                Label("Tuck \(name) in when sleepy; they walk to bed and wake up by themselves once rested.", systemImage: "moon")
                Label("They grow from baby to kid (level 3), teen (5) and grown-up (8).", systemImage: "leaf")
                Label("Tap anywhere in their world and they’ll walk over.", systemImage: "figure.walk")
                Label("Care earns xp. Levels unlock new foods, outfits and toys.", systemImage: "star")
                Label("Both caring on the same day grows your streak and gives bonus xp.", systemImage: "flame")
                Label("\(name) never gets sick or runs away. They just miss you.", systemImage: "heart")
                Label("Once they’re grown up and level \(PetRules.forestLevel), you can both choose to let them live in the forest. They leave you an egg, and you can visit them anytime.", systemImage: "tree")
            }
            .navigationTitle("How it works").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
        .tint(.usTint)
    }
}

/// Fetch physics, kept apart from drawing so a test can play it. Screen points, y down.
struct FetchSim {
    enum State { case ready, held, flying }
    enum Event: Equatable { case wall, ground, caught(Int) }
    var size: CGSize
    var ground: CGFloat                 // y of the grass
    var toy: PetRules.Toy
    var state = State.ready
    var ball: CGPoint = .zero
    var v = CGVector.zero
    var spin: CGFloat = 0               // radians, so it rolls
    var petX: CGFloat
    var tricks = 0                      // wall and ceiling bounces this throw
    var score = 0, fetches = 0, best = 0
    var air: CGFloat = 0                // seconds since the throw
    static let r: CGFloat = 26, petSpeed: CGFloat = 380

    init(size: CGSize, ground: CGFloat, toy: PetRules.Toy) {
        self.size = size; self.ground = ground; self.toy = toy; petX = size.width / 2
        ball = mouth
    }

    /// How high the pet jumps: up to meet a ball that's just over its head.
    var leap: CGFloat { state == .flying && abs(ball.x - petX) < 60 ? min(110, max(0, ground - 150 - ball.y)) : 0 }

    /// Where the pet holds the ball between throws.
    var mouth: CGPoint { CGPoint(x: petX, y: ground - 135) }

    mutating func hold(_ p: CGPoint) {
        guard state != .flying else { return }
        state = .held
        ball = CGPoint(x: min(max(p.x, Self.r), size.width - Self.r), y: min(max(p.y, Self.r), ground - Self.r))
    }

    /// A flick throws it; a tap (no real speed) tosses it up a little. Once it's flying it's the pet's job.
    mutating func toss(_ flick: CGVector) {
        guard state != .flying else { return }
        let len = hypot(flick.dx, flick.dy), cap: CGFloat = 2600
        v = len < 80 ? CGVector(dx: .random(in: -300...300), dy: -1100) : len > cap ? CGVector(dx: flick.dx / len * cap, dy: flick.dy / len * cap) : flick
        state = .flying; tricks = 0; air = 0
    }

    mutating func step(_ dt: CGFloat) -> Event? {
        var event: Event?
        if state != .flying {
            petX += max(-Self.petSpeed * dt, min(Self.petSpeed * dt, size.width / 2 - petX))   // trots back to the middle
            if state == .ready { ball = mouth }
            return nil
        }
        air += dt
        v.dy += toy.gravity * dt
        v.dx *= 1 - toy.drag * dt; v.dy *= 1 - toy.drag * dt
        ball.x += v.dx * dt; ball.y += v.dy * dt
        spin += v.dx * dt / Self.r
        let r = Self.r
        if ball.x < r { ball.x = r; v.dx = abs(v.dx) * toy.bounce; tricks += 1; event = .wall }
        if ball.x > size.width - r { ball.x = size.width - r; v.dx = -abs(v.dx) * toy.bounce; tricks += 1; event = .wall }
        if ball.y < r { ball.y = r; v.dy = abs(v.dy) * toy.bounce; tricks += 1; event = .wall }
        if ball.y > ground - r {
            ball.y = ground - r
            if v.dy > 120 { event = event ?? .ground }
            v.dy = v.dy < 120 ? 0 : -v.dy * toy.bounce   // small bounces settle into a roll
            v.dx = v.dx * 0.9 + .random(in: -toy.wobble...max(toy.wobble, 0.001)) * (v.dy == 0 ? 0 : 1)
            if v.dy == 0 { v.dx *= 1 - 2 * dt }          // rolling friction
        }
        // The pet chases it, a bit slower than a good throw, and jumps for it.
        let dx = ball.x - petX
        petX += max(-Self.petSpeed * dt, min(Self.petSpeed * dt, dx))
        petX = min(max(petX, 50), size.width - 50)
        if air > 0.3, abs(ball.x - petX) < 48, ball.y > ground - 260 {
            let points = 1 + tricks
            score += points; fetches += 1; best = max(best, points)
            state = .ready; v = .zero; ball = mouth
            event = .caught(points)
        }
        return event
    }
}

/// Play: fetch. Flick the toy, bounce it off the walls for trick points, and the pet runs and jumps to catch it. Better toys unlock as they level up.
struct FetchGame: View {
    let pet: Pet
    let done: (Int) -> Void
    @AppStorage("fetchToy") private var toyName = "Tennis ball"
    @State private var sim: FetchSim?
    @State private var start = Date.now
    @State private var over = false
    @State private var cheer = false
    @State private var shout: (text: String, id: Int)?
    static let length = 30.0

    private var level: Int { PetRules.level(pet.xp) }
    private var toy: PetRules.Toy {
        PetRules.toys.first { $0.name == toyName && $0.level <= level } ?? PetRules.toys[0]
    }

    var body: some View {
        GeometryReader { g in
            let ground = g.size.height + g.safeAreaInsets.bottom - 6 * CGFloat(PixelScene.groundRows) + 8
            ZStack(alignment: .top) {
                TimelineView(.animation(minimumInterval: 1 / 6)) { tl in
                    PixelScene(night: false, time: tl.date.timeIntervalSinceReferenceDate, bed: false, bowl: false, pixel: 6)
                }
                .ignoresSafeArea()
                if let s = sim {
                    TimelineView(.animation(minimumInterval: 1 / 10)) { tl in
                        let moving = s.state == .flying && abs(s.ball.x - s.petX) > 4
                        PetArt(pet, pose: cheer || s.leap > 0 ? .cheer : moving ? .walk : .idle, frame: Int(tl.date.timeIntervalSinceReferenceDate * 9),
                               facing: s.ball.x < s.petX ? -1 : 1)
                            .frame(width: 150, height: 150)
                    }
                    .position(x: s.petX, y: ground - 67 - s.leap)
                    if let shout {
                        Text(shout.text).font(.title3.weight(.heavy)).foregroundColor(.white).shadow(radius: 3)
                            .position(x: s.petX, y: ground - 190).transition(.scale.combined(with: .opacity)).id(shout.id)
                    }
                    if !over {
                        Text(s.toy.emoji).font(.system(size: 50)).rotationEffect(.radians(s.spin))
                            .frame(width: 84, height: 84).contentShape(Circle())
                            .position(s.ball)
                            .gesture(DragGesture(minimumDistance: 0)
                                .onChanged { v in if sim?.state != .flying { sim?.hold(v.location) } }
                                .onEnded { v in
                                    let f = CGVector(dx: (v.predictedEndLocation.x - v.location.x) * 3, dy: (v.predictedEndLocation.y - v.location.y) * 3)
                                    sim?.toss(f)
                                })
                            .accessibilityElement().accessibilityLabel("Throw \(s.toy.name)").accessibilityAddTraits(.isButton)
                            .accessibilityAction { sim?.toss(CGVector(dx: .random(in: -900...900), dy: -1600)) }
                    }
                }
                hud
                if over, let s = sim {
                    VStack(spacing: 12) {
                        Text("\(s.score) points!").font(.title.weight(.bold))
                        Text("\(s.fetches) fetches\(s.best > 1 ? " · best trick shot +\(s.best)" : "")").font(.subheadline)
                        Text(s.score > 12 ? "\(pet.name) is over the moon 🤩" : s.score > 0 ? "\(pet.name) had fun 💕" : "\(pet.name) is still waiting to play")
                        PrimaryButton("Done") { done(s.score) }.frame(maxWidth: 240)
                    }
                    .foregroundColor(Color(white: 0.15))
                    .padding(28).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .frame(maxHeight: .infinity)
                }
            }
            .onChange(of: toyName) { _ in sim?.toy = toy }
            .task {
                sim = FetchSim(size: g.size, ground: ground, toy: toy)
                start = .now
                var last = Date.now
                while !Task.isCancelled && !over {
                    try? await Task.sleep(nanoseconds: 16_000_000)
                    let now = Date.now, dt = min(CGFloat(now.timeIntervalSince(last)), 0.05)
                    last = now
                    if let e = sim?.step(dt) { react(e) }
                    let t = now.timeIntervalSince(start)   // the last throw gets to land, within reason
                    if t >= Self.length && sim?.state != .flying || t >= Self.length + 8 { withAnimation { over = true } }
                }
            }
        }
    }

    private var hud: some View {
        VStack(spacing: 10) {
            TimelineView(.periodic(from: start, by: 0.25)) { tl in
                let left = max(0, Int((Self.length - tl.date.timeIntervalSince(start)).rounded(.up)))
                HStack {
                    Text("\(sim?.score ?? 0) pts").font(.title2.weight(.bold).monospacedDigit())
                    Spacer()
                    Text(over ? "Time!" : left == 0 ? "Last throw!" : "\(left) s").font(.title2.weight(.bold).monospacedDigit())
                    if !over {
                        Button { withAnimation { over = true } } label: { Image(systemName: "xmark.circle.fill").font(.title2) }
                            .accessibilityLabel("Stop")
                    }
                }
                .foregroundColor(Color(white: 0.15))
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PetRules.toys, id: \.name) { t in
                        let open = level >= t.level, on = t.name == toy.name
                        Button { toyName = t.name } label: {
                            Text(open ? t.emoji : "🔒 Lv \(t.level)").font(open ? .title3 : .caption.weight(.bold))
                                .frame(minWidth: 44, minHeight: 40).padding(.horizontal, 6)
                                .background(on ? Color.white.opacity(0.85) : Color.white.opacity(0.35), in: Capsule())
                        }
                        .disabled(!open)
                        .accessibilityLabel(open ? t.name : "\(t.name), unlocks at level \(t.level)")
                    }
                }
                .padding(.horizontal, 20)
            }
            .foregroundColor(Color(white: 0.15))
            if sim?.state == .ready, sim?.fetches == 0 {
                Text("Flick the \(toy.name.lowercased()) and \(pet.name) fetches it. Bounce it off the walls for trick points!")
                    .font(.footnote.weight(.semibold)).multilineTextAlignment(.center).foregroundColor(Color(white: 0.2))
                    .padding(.horizontal, 32)
            }
        }
        .padding(.top, 12)
    }

    private func react(_ e: FetchSim.Event) {
        switch e {
        case .wall: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .ground: UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
        case .caught(let n):
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) {
                cheer = true
                shout = (n > 1 ? "+\(n) Trick shot!" : "+1", (shout?.id ?? 0) + 1)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { withAnimation { cheer = false; shout = nil } }
        }
    }
}

/// The row at the top of Together: your pets, live, or an invitation to adopt.
struct PetCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tl in
            let pets = model.pets.map { PetRules.advance($0, to: tl.date) }
            HStack(spacing: 10) {
                if let p = pets.first {
                    HStack(spacing: -14) {
                        ForEach(pets.prefix(3)) { q in PetArt(q, frame: Int(tl.date.timeIntervalSinceReferenceDate), facing: 1).frame(width: 60, height: 60) }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(pets.count == 1 ? p.name : pets.map(\.name).joined(separator: ", ")).font(.headline).lineLimit(1)
                        Text(pets.count > 1 ? "\(pets.count) pets\(pets.contains(where: PetRules.needsCare) ? " · someone needs you" : " · all happy")"
                             : p.egg != nil ? "An egg · tap to help it hatch 🥚"
                             : "\(PetRules.moodWord(PetRules.mood(p))) · \(PixelPet.Stage.of(level: PetRules.level(p.xp)).title) · Lv \(PetRules.level(p.xp))\(PetRules.streak(p) > 0 ? " · 🔥 \(PetRules.streak(p))" : "")")
                            .font(.caption).foregroundColor(pets.contains(where: PetRules.needsCare) ? .usCancel : .usInk2).lineLimit(2)
                    }
                } else {
                    PetArt(species: .cat, colour: 1, stage: .baby, mood: .happy, facing: 1).frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Adopt a pet together").font(.headline)
                        Text("Feed, play and cuddle them from both phones").font(.caption).foregroundColor(.usInk2)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }
}
