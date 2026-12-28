import SwiftUI
import UserNotifications

/// The pet you both look after. One shared document; everything else is worked out from it (PetRules).
struct Pet: Codable, Equatable, Sendable, Identifiable {
    enum Species: String, Codable, CaseIterable, Identifiable, Sendable {
        case cat, dog, bunny, bear, fox, panda, penguin, frog
        var id: Self { self }
        var title: String { rawValue.capitalized }
        /// What they chase in Play.
        var toy: String { ["cat": "🐟", "dog": "🦴", "bunny": "🥕", "bear": "🍯", "fox": "🫐", "panda": "🎋", "penguin": "🐟", "frog": "🪰"][rawValue]! }
        var fixedColours: Bool { self == .panda || self == .penguin }
    }
    enum Mood: String { case egg, sleeping, hungry, dirty, tired, bored, ecstatic, happy, content }
    struct Entry: Codable, Equatable, Sendable { var by: Person; var at: Date; var text: String; var system: Bool? = nil }

    var id = UUID()
    var name: String
    var species: Species
    var colour: Int
    var born = Date.now
    var at = Date.now                // when the numbers below were true; PetRules.advance moves them on
    var food = 80.0, fun = 80.0, energy = 80.0, clean = 90.0   // 0…100
    var xp = 0
    var asleep: Date?
    var wear: String?
    var log: [Entry] = []            // newest first
    var cared: [String: String] = [:]   // Person.rawValue → day key of their last care
    var streak = 0
    var streakDay = ""
    var best = 0
    var egg: [String: Int]?          // still an egg: warming taps per Person.rawValue; nil once hatched
    var bye: [String]?               // who has said they're ready to let them go to the forest (Person.rawValue)
    var forest: Date?                // when they went to live in the forest; set = no longer at home
}

enum PetAction: Equatable, Sendable {
    case feed(String), play(Int), cuddle, bath, sleep, wake, wear(String?), rename(String)
    case warm(alone: Bool)           // tap the egg; `alone` = demo, no second phone to warm it too
    case farewell(alone: Bool), stay // say you're ready to let them go to the forest / take it back
    var isCare: Bool { switch self { case .feed, .play, .cuddle, .bath, .sleep, .warm: true; default: false } }
}

enum PetRules {
    struct Food { let emoji: String; let name: String; let food: Double; let fun: Double; let level: Int }
    struct Wearable { let id: String; let emoji: String; let name: String; let level: Int }
    /// Fetch toys. gravity in pt/s², bounce kept per hit (0…1), drag per second, wobble = random sideways kick on landing.
    struct Toy { let emoji: String; let name: String; let level: Int; let gravity: CGFloat; let bounce: CGFloat; var drag: CGFloat = 0.15; var wobble: CGFloat = 0 }

    static let foods = [
        Food(emoji: "🍓", name: "Strawberries", food: 15, fun: 6, level: 1), Food(emoji: "🍙", name: "Rice ball", food: 30, fun: 2, level: 1),
        Food(emoji: "🥕", name: "Carrot", food: 22, fun: 2, level: 1), Food(emoji: "🥨", name: "Pretzel", food: 26, fun: 5, level: 2),
        Food(emoji: "🍪", name: "Cookie", food: 10, fun: 12, level: 2), Food(emoji: "🍛", name: "Curry", food: 38, fun: 6, level: 3),
        Food(emoji: "🍕", name: "Pizza", food: 35, fun: 8, level: 4), Food(emoji: "🍣", name: "Sushi", food: 30, fun: 10, level: 5),
        Food(emoji: "🥭", name: "Mango", food: 20, fun: 12, level: 6), Food(emoji: "🧁", name: "Cupcake", food: 14, fun: 16, level: 7),
        Food(emoji: "🍜", name: "Ramen", food: 42, fun: 8, level: 8), Food(emoji: "🎂", name: "Cake", food: 25, fun: 22, level: 10),
    ]
    static let wearables = [
        Wearable(id: "bow", emoji: "🎀", name: "Bow", level: 2), Wearable(id: "flower", emoji: "🌸", name: "Flower", level: 3),
        Wearable(id: "glasses", emoji: "👓", name: "Glasses", level: 4), Wearable(id: "scarf", emoji: "🧣", name: "Scarf", level: 5),
        Wearable(id: "cap", emoji: "🧢", name: "Cap", level: 6), Wearable(id: "star", emoji: "⭐️", name: "Star clip", level: 7),
        Wearable(id: "tophat", emoji: "🎩", name: "Top hat", level: 8), Wearable(id: "crown", emoji: "👑", name: "Crown", level: 10),
        Wearable(id: "partyhat", emoji: "🎉", name: "Party hat", level: 1),
    ]

    /// Points per hour. Awake: a full tummy lasts about a day; asleep everything slows and energy refills.
    enum Rate {
        static let food = 4.0, fun = 3.5, clean = 2.0, energy = 4.0
        static let sleepFood = 2.0, sleepFun = 1.0, sleepClean = 1.0, sleepEnergy = 15.0
    }

    static let toys = [
        Toy(emoji: "🎾", name: "Tennis ball", level: 1, gravity: 1500, bounce: 0.72),
        Toy(emoji: "⚽️", name: "Football", level: 2, gravity: 1700, bounce: 0.6),
        Toy(emoji: "🏀", name: "Basketball", level: 3, gravity: 1600, bounce: 0.85),
        Toy(emoji: "🥏", name: "Frisbee", level: 4, gravity: 420, bounce: 0.45, drag: 0.6),
        Toy(emoji: "🏈", name: "Rugby ball", level: 5, gravity: 1600, bounce: 0.7, wobble: 500),
        Toy(emoji: "🎈", name: "Balloon", level: 6, gravity: 140, bounce: 0.9, drag: 0.9),
        Toy(emoji: "🪩", name: "Disco ball", level: 8, gravity: 1400, bounce: 0.95, drag: 0.05),
        Toy(emoji: "⭐️", name: "Shooting star", level: 10, gravity: 900, bounce: 1, drag: 0),
    ]

    // MARK: The forest: once they're all grown up, you both choose when they go to live there

    static let forestLevel = 10
    static func forestReady(_ p: Pet) -> Bool { p.egg == nil && p.forest == nil && level(p.xp) >= forestLevel }

    /// Their story, for the forest: worked out from the log they leave behind.
    struct Story { let days: Int; let food: String?; let byCount: [Person: Int]; let first: Pet.Entry?; let last: Pet.Entry? }
    static func story(_ p: Pet) -> Story {
        let end = p.forest ?? .now, own = p.log.filter { $0.system == nil }
        let fed = own.compactMap { $0.text.hasPrefix("fed") ? $0.text.split(separator: " ").last.map(String.init) : nil }
        let food = Dictionary(fed.map { ($0, 1) }, uniquingKeysWith: +).max { $0.value < $1.value }?.key
        let byCount = Dictionary(own.map { ($0.by, 1) }, uniquingKeysWith: +)
        return Story(days: max(1, Int(end.timeIntervalSince(p.born) / 86400)), food: food, byCount: byCount, first: p.log.last, last: own.first)
    }

    // MARK: Levels: level n starts at 25·n·(n−1) xp (L2 50, L3 150, L5 500, L10 2250)

    static func level(_ xp: Int) -> Int { Int((1 + (1 + 4 * Double(max(xp, 0)) / 25).squareRoot()) / 2) }
    static func xpFor(_ level: Int) -> Int { 25 * level * (level - 1) }
    static func progress(_ xp: Int) -> Double {
        let l = level(xp)
        return Double(xp - xpFor(l)) / Double(xpFor(l + 1) - xpFor(l))
    }

    /// Same day on both phones (UTC), like the question of the day.
    static func day(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC"); return f.string(from: d)
    }

    // MARK: Time passing

    /// The pet as it is at `t`: numbers drift down, a sleeping pet wakes once rested, an exhausted one dozes off.
    static func advance(_ pet: Pet, to t: Date) -> Pet {
        var p = pet
        if p.egg != nil { p.at = t; return p }   // an egg just waits
        var left = t.timeIntervalSince(p.at) / 3600
        guard left > 0 else { return p }
        for _ in 0..<6 where left > 1e-9 {
            if p.asleep != nil {
                let need = max(0, (100 - p.energy) / Rate.sleepEnergy), h = min(left, need)
                p.food -= Rate.sleepFood * h; p.fun -= Rate.sleepFun * h; p.clean -= Rate.sleepClean * h; p.energy += Rate.sleepEnergy * h
                left -= h
                if h >= need { p.asleep = nil }
            } else {
                let empty = p.energy / Rate.energy, h = min(left, empty)
                p.food -= Rate.food * h; p.fun -= Rate.fun * h; p.clean -= Rate.clean * h; p.energy -= Rate.energy * h
                left -= h
                if left > 1e-9 { p.asleep = t.addingTimeInterval(-left * 3600) }
            }
            clamp(&p)
        }
        p.at = t
        return p
    }

    private static func clamp(_ p: inout Pet) {
        p.food = min(max(p.food, 0), 100); p.fun = min(max(p.fun, 0), 100)
        p.energy = min(max(p.energy, 0), 100); p.clean = min(max(p.clean, 0), 100)
    }

    static func mood(_ p: Pet) -> Pet.Mood {
        if p.egg != nil { return .egg }
        if p.asleep != nil { return .sleeping }
        if p.food < 20 { return .hungry }
        if p.clean < 20 { return .dirty }
        if p.energy < 15 { return .tired }
        if p.fun < 20 { return .bored }
        let avg = (p.food + p.fun + p.energy + p.clean) / 4
        return avg > 85 ? .ecstatic : avg > 60 ? .happy : .content
    }

    static func needsCare(_ p: Pet) -> Bool { [.hungry, .dirty, .tired, .bored].contains(mood(p)) }

    static func moodWord(_ m: Pet.Mood) -> String {
        ["egg": "Waiting to hatch", "sleeping": "Asleep", "hungry": "Hungry", "dirty": "Needs a bath", "tired": "Sleepy", "bored": "Bored",
         "ecstatic": "Over the moon", "happy": "Happy", "content": "Content"][m.rawValue]!
    }

    /// Days in a row you both cared; broken once a whole day passes without it.
    static func streak(_ p: Pet, at t: Date = .now) -> Int {
        p.streakDay == day(t) || p.streakDay == day(t.addingTimeInterval(-86400)) ? p.streak : 0
    }

    // MARK: Caring

    /// Applies `a` by `by` at `t`. Returns why it can't happen (asleep, full…), or nil when it did.
    static func act(_ pet: inout Pet, _ a: PetAction, by: Person, at t: Date = .now) -> String? {
        var p = advance(pet, to: t)
        let before = level(p.xp), n = p.name, asleep = p.asleep != nil
        func note(_ text: String) { p.log.insert(.init(by: by, at: t, text: text), at: 0) }
        if p.forest != nil { return "\(n) lives in the forest now 🌲" }
        if p.egg != nil {
            switch a { case .warm, .rename: break; default: return "\(n) hasn’t hatched yet. Keep the egg warm 🥚" }
        }
        switch a {
        case .warm(let alone):
            guard var e = p.egg else { return "\(n) has already hatched" }
            e[by.rawValue, default: 0] += 1
            if e[by.rawValue]! >= hatchTaps && (alone || e[by.partner.rawValue, default: 0] >= hatchTaps) {
                p.egg = nil
                p.born = t; p.at = t
                p.food = 70; p.fun = 85; p.energy = 90; p.clean = 95
                p.xp += 10
                p.log.insert(.init(by: by, at: t, text: "\(n) hatched! 🐣 Say hello", system: true), at: 0)
            } else {
                p.egg = e
                if e[by.rawValue] == 1 { note("warmed the egg 🥚") }
            }
        case .feed(let emoji):
            guard let f = foods.first(where: { $0.emoji == emoji }) else { return "That’s not on the menu" }
            if before < f.level { return "\(f.name) unlocks at level \(f.level)" }
            if asleep { return "\(n) is asleep 💤" }
            if p.food > 92 { return "\(n) is full! 😋" }
            p.food += f.food; p.fun += f.fun; p.xp += 5; note("fed \(n) \(emoji)")
        case .play(let caught):
            if asleep { return "\(n) is asleep 💤" }
            if p.energy < 15 { return "\(n) is too tired to play. Tuck them in 🌙" }
            p.fun += min(40, 10 + Double(caught) * 2.5); p.energy -= 12; p.food -= 4; p.xp += 5 + min(caught, 20) / 2
            note("played fetch with \(n) · \(caught) points")
        case .cuddle:
            p.fun += asleep ? 3 : 8
            // Stroking for a while is one cuddle, not fifty.
            if !p.log.contains(where: { $0.by == by && $0.text.hasPrefix("cuddled") && t.timeIntervalSince($0.at) < 600 }) {
                p.xp += 2; note("cuddled \(n)")
            }
        case .bath:
            if asleep { return "\(n) is asleep 💤" }
            if p.clean > 85 { return "\(n) is already squeaky clean ✨" }
            p.clean = 100; p.fun -= 3; p.xp += 5; note("gave \(n) a bath 🫧")
        case .sleep:
            if asleep { return "\(n) is already asleep" }
            if p.energy > 85 { return "\(n) isn’t sleepy yet" }
            p.asleep = t; note("tucked \(n) in 🌙")
        case .wake:
            if !asleep { return "\(n) is already awake" }
            p.asleep = nil; p.fun -= 5; note("woke \(n) up ☀️")
        case .wear(let id):
            if let id {
                guard let w = wearables.first(where: { $0.id == id }) else { return "That’s not in the wardrobe" }
                if before < w.level { return "\(w.name) unlocks at level \(w.level)" }
                p.wear = id; note("dressed \(n) in \(w.emoji)")
            } else { p.wear = nil }
        case .farewell(let alone):
            if !forestReady(p) { return "\(n) isn’t ready for the forest yet. They go once they’re grown up and level \(forestLevel)" }
            var b = p.bye ?? []
            if !b.contains(by.rawValue) { b.append(by.rawValue) }
            p.bye = b
            if alone || b.contains(by.partner.rawValue) {
                p.forest = t; p.asleep = nil
                p.log.insert(.init(by: by, at: t, text: "\(n) went to live in the forest 🌲", system: true), at: 0)
            } else { note("is ready to let \(n) go to the forest 🌲") }
        case .stay:
            p.bye = (p.bye ?? []).filter { $0 != by.rawValue }
            if p.bye?.isEmpty == true { p.bye = nil }
        case .rename(let new):
            let new = String(new.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
            if new.isEmpty || new == n { return "Pick a new name" }
            p.name = new; note("renamed \(n) to \(new)")
        }
        clamp(&p)
        if a.isCare {
            let today = day(t)
            p.cared[by.rawValue] = today
            if p.cared[by.partner.rawValue] == today && p.streakDay != today {
                p.streak = p.streakDay == day(t.addingTimeInterval(-86400)) ? p.streak + 1 : 1
                p.streakDay = today; p.best = max(p.best, p.streak); p.xp += 10
                p.log.insert(.init(by: by, at: t, text: "You both cared for \(p.name) today · 🔥 \(p.streak) day\(p.streak == 1 ? "" : "s")", system: true), at: 0)
            }
        }
        let after = level(p.xp)
        if PixelPet.Stage.of(level: after) != PixelPet.Stage.of(level: before) {
            p.log.insert(.init(by: by, at: t, text: "\(p.name) grew up into a \(PixelPet.Stage.of(level: after).title.lowercased())! ✨", system: true), at: 0)
        }
        if after > before {
            let unlocked = (foods.filter { $0.level == after }.map(\.emoji) + wearables.filter { $0.level == after }.map(\.emoji)).joined(separator: " ")
            p.log.insert(.init(by: by, at: t, text: "\(p.name) reached level \(after) 🎉\(unlocked.isEmpty ? "" : " Unlocked \(unlocked)")", system: true), at: 0)
        }
        p.log = Array(p.log.prefix(40))
        pet = p
        return nil
    }

    /// What the pet says. Changes with its mood and what each of you did; stable within the hour so it doesn't flicker.
    /// Taps each of you gives the egg before it hatches.
    static let hatchTaps = 3

    static func line(_ p: Pet, me: Person, at t: Date = .now) -> String {
        let partner = me.partner
        let hour = Int(t.timeIntervalSince1970 / 3600)
        func pick(_ l: [String]) -> String { l[hour % l.count] }
        if let e = p.egg {
            let mine = e[me.rawValue, default: 0], theirs = e[partner.rawValue, default: 0]
            if mine >= hatchTaps && theirs < hatchTaps { return "*wobble* …waiting for \(partner.name) to warm me too" }
            if theirs >= hatchTaps && mine < hatchTaps { return "\(partner.name) kept me warm! Your turn 🥚" }
            return pick(["*wobble wobble* 🥚", "Something’s moving inside…", "Tap to keep me warm, both of you!"])
        }
        switch mood(p) {
        case .egg: return "🥚"
        case .sleeping: return "Zzz… 💤"
        case .hungry: return pick(["My tummy is rumbling… 🥺", "Is it snack time? 🍓", "I could eat a whole rice ball…"])
        case .dirty: return "I rolled in something. Bath? 🛁"
        case .tired: return "So… sleepy… tuck me in? 🌙"
        case .bored: return "Play with me? \(p.species.toy)"
        default: break
        }
        let twoDays = day(t.addingTimeInterval(-2 * 86400))
        if let last = p.cared[partner.rawValue], last < twoDays { return "I miss \(partner.name)… tell them to visit me 🥺" }
        if let fed = p.log.first(where: { $0.by == partner && $0.system == nil && $0.text.hasPrefix("fed") && t.timeIntervalSince($0.at) < 3 * 3600 }) {
            return "\(partner.name) gave me \(fed.text.split(separator: " ").last ?? "a treat") earlier!"
        }
        let s = streak(p, at: t)
        var lines = ["I love you two 💕", "You’re my favourite humans", "Did you two hug today? Try Hold 🤲",
                     "Tell \(partner.name) I said hi 👋", "What are we doing today?"]
        if s > 1 { lines.append("\(s) days in a row, keep it going 🔥") }
        if mood(p) == .ecstatic { lines = ["Best day ever!! 💞", "I’m so happy I could zoom 💨"] + lines }
        if forestReady(p) {
            let b = p.bye ?? []
            if b.contains(partner.rawValue) && !b.contains(me.rawValue) { return "\(partner.name) said I can go to the forest. Whenever you’re ready 🌲" }
            if b.contains(me.rawValue) { return "Waiting for \(partner.name) to say goodbye too 🌲" }
            lines = ["I keep dreaming about the big trees 🌲", "I think the forest is calling me… whenever you’re ready", "I’m all grown up now 🥹"] + lines
        }
        return pick(lines)
    }

    static func adopt(name: String, species: Pet.Species, colour: Int, by: Person, at t: Date = .now) -> Pet {
        var p = Pet(name: name, species: species, colour: colour, born: t, at: t)
        p.egg = [:]
        p.log = [.init(by: by, at: t, text: "brought home \(name)’s egg 🥚")]
        return p
    }
}

#if !WIDGET
/// Reminders from the pet on this phone: when it gets hungry, and when it wakes up.
enum PetNotify {
    @MainActor static func schedule(_ pets: [Pet]) {
        let c = UNUserNotificationCenter.current()
        c.getPendingNotificationRequests { reqs in
            c.removePendingNotificationRequests(withIdentifiers: reqs.map(\.identifier).filter { $0.hasPrefix("pet") })
        }
        ForestPostcard.schedule()
        for pet in pets {
            let p = PetRules.advance(pet, to: .now)
            if p.egg != nil { continue }
            if p.asleep != nil {
                let hours = (100 - p.energy) / PetRules.Rate.sleepEnergy
                Notify.at(.now.addingTimeInterval(hours * 3600), "\(p.name) woke up ☀️", "Come say good morning in Us.", id: "petAwake-\(p.id)")
            } else if p.food > 25 {
                let hours = (p.food - 25) / PetRules.Rate.food
                Notify.at(.now.addingTimeInterval(hours * 3600), "\(p.name) is getting hungry 🥺", "Open Us and give them a snack.", id: "petHungry-\(p.id)")
            }
        }
    }
}
#endif

// MARK: Pixel art: every pet is drawn from code on a 32×32 grid, outlined and shaded, so it can grow and move

enum PixelPet {
    static let n = 32
    enum Pose { case idle, walk, sit, sleep, eat, cheer }

    /// Grows with level: baby → kid (L3) → teen (L5) → grown-up (L8).
    enum Stage: Int, CaseIterable {
        case baby, kid, teen, adult
        var title: String { ["Baby", "Kid", "Teen", "Grown-up"][rawValue] }
        var fromLevel: Int { [1, 3, 5, 8][rawValue] }
        static func of(level: Int) -> Stage { level >= 8 ? .adult : level >= 5 ? .teen : level >= 3 ? .kid : .baby }
        var next: Stage? { Stage(rawValue: rawValue + 1) }
    }

    // Colour roles in a sprite; `palette` turns them into colours for one pet.
    static let line: UInt8 = 1, body: UInt8 = 2, shade: UInt8 = 3, light: UInt8 = 4, belly: UInt8 = 5, pink: UInt8 = 6
    static let eye: UInt8 = 7, white: UInt8 = 8, accent: UInt8 = 9, patch: UInt8 = 10, blue: UInt8 = 11, mouth: UInt8 = 12
    static let red: UInt8 = 13, gold: UInt8 = 14, cobalt: UInt8 = 15, leaf: UInt8 = 16, dirt: UInt8 = 17, shell: UInt8 = 18, shellShade: UInt8 = 19
    static let rim: UInt8 = 20, deep: UInt8 = 21      // outline in a dark tone of the coat; the darkest shading

    static let coats: [(name: String, body: UInt32, shade: UInt32, light: UInt32)] = [
        ("Cream", 0xF6E3C4, 0xD9B98A, 0xFFF6E6), ("Peach", 0xF9C3A6, 0xE09170, 0xFFE2D3), ("Caramel", 0xD9A066, 0xAE7740, 0xF0C894),
        ("Grey", 0xC9C9D3, 0x9A9AAE, 0xE9E9F0), ("Pink", 0xF7B5C8, 0xDC849F, 0xFFDCE6), ("Mint", 0xB5E3CB, 0x7FC2A2, 0xDDF5E9),
        ("Lilac", 0xD3C1F2, 0xA48CDB, 0xECE3FB), ("Sky", 0xB3D7F4, 0x7EB2E0, 0xDDEEFB),
    ]

    static func hex(_ h: UInt32) -> Color {
        Color(red: Double(h >> 16 & 0xFF) / 255, green: Double(h >> 8 & 0xFF) / 255, blue: Double(h & 0xFF) / 255)
    }

    /// Mixes two colours: `t` 0 = a, 1 = b.
    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func ch(_ v: UInt32, _ s: UInt32) -> Double { Double(v >> s & 0xFF) }
        func m(_ s: UInt32) -> UInt32 { UInt32((ch(a, s) * (1 - t) + ch(b, s) * t).rounded()) << s }
        return m(16) | m(8) | m(0)
    }

    /// Colours for one pet, by role (index 0 is see-through).
    static func palette(_ s: Pet.Species, _ colour: Int) -> [UInt32] {
        var coat = coats[min(max(colour, 0), coats.count - 1)]
        var belly: UInt32 = 0xFFF8EE, patchC: UInt32 = 0x4A2C2A
        if s == .panda { coat = ("", 0xF4F2EE, 0xCFCBC4, 0xFFFFFF); patchC = 0x2B2B33 }
        if s == .penguin { coat = ("", 0x3A4A7A, 0x26325A, 0x5868A0); belly = 0xF7F7F7 }
        let ink: UInt32 = 0x2A1E2C
        return [0, ink, coat.body, coat.shade, coat.light, belly, 0xF28CAB, 0x1E1620, 0xFFFFFF, 0xF5A341, patchC, 0x7CC4F5, 0x8E2B3B,
                0xE2394A, 0xF7C948, 0x3E6FD8, 0x5BBF6A, 0x8A5A3C, 0xF8F0E1, 0xE0D0B4,
                mix(coat.shade, ink, 0.62), mix(coat.shade, ink, 0.28)]
    }

    /// The grid as a 32×32 bitmap, mirrored when facing left. Shown scaled up without smoothing, so every pixel stays sharp.
    static func image(_ g: Grid, _ pal: [UInt32], mirrored: Bool) -> CGImage? {
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        for y in 0..<n { for x in 0..<n {
            let v = Int(g[mirrored ? n - 1 - x : x, y])
            guard v != 0 else { continue }
            let c = pal[v], i = (y * n + x) * 4
            bytes[i] = UInt8(c >> 16 & 0xFF); bytes[i + 1] = UInt8(c >> 8 & 0xFF); bytes[i + 2] = UInt8(c & 0xFF); bytes[i + 3] = 255
        } }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    struct Grid {
        var px = [UInt8](repeating: 0, count: n * n)
        subscript(x: Int, y: Int) -> UInt8 {
            get { (0..<n).contains(x) && (0..<n).contains(y) ? px[y * n + x] : 0 }
            set { if (0..<n).contains(x) && (0..<n).contains(y) { px[y * n + x] = newValue } }
        }
        mutating func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ c: UInt8, over: Set<UInt8>? = nil) {
            for y in 0..<n { for x in 0..<n {
                let dx = (Double(x) + 0.5 - cx) / rx, dy = (Double(y) + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1, over == nil || over!.contains(self[x, y]) { self[x, y] = c }
            } }
        }
        mutating func tri(_ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), _ col: UInt8, over: Set<UInt8>? = nil) {
            func side(_ p: (Double, Double), _ q: (Double, Double), _ r: (Double, Double)) -> Double { (p.0 - r.0) * (q.1 - r.1) - (q.0 - r.0) * (p.1 - r.1) }
            for y in 0..<n { for x in 0..<n {
                let pt = (Double(x) + 0.5, Double(y) + 0.5)
                let d1 = side(pt, a, b), d2 = side(pt, b, c), d3 = side(pt, c, a)
                let neg = d1 < 0 || d2 < 0 || d3 < 0, pos = d1 > 0 || d2 > 0 || d3 > 0
                if !(neg && pos), over == nil || over!.contains(self[x, y]) { self[x, y] = col }
            } }
        }
        mutating func dot(_ x: Int, _ y: Int, _ c: UInt8) { self[x, y] = c }
        /// Draws a little pattern: each character is a colour (see `key`), "." leaves the pixel alone.
        mutating func stamp(_ rows: [String], _ x0: Int, _ y0: Int) {
            let key: [Character: UInt8] = ["r": red, "y": gold, "p": pink, "b": cobalt, "k": line, "w": white, "g": leaf, "o": accent]
            for (j, row) in rows.enumerated() { for (i, ch) in row.enumerated() { if let c = key[ch] { self[x0 + i, y0 + j] = c } } }
        }
        /// A dark line around everything drawn so far.
        mutating func outline() {
            var out = self
            for y in 0..<n { for x in 0..<n where self[x, y] == 0 {
                if [(1, 0), (-1, 0), (0, 1), (0, -1)].contains(where: { let v = self[x + $0.0, y + $0.1]; return v != 0 && v != rim }) { out[x, y] = rim }
            } }
            self = out
        }
    }

    static let fur: Set<UInt8> = [body, shade, light]

    /// One frame of one pet, side on, facing right (the view mirrors it to face left).
    static func sprite(_ s: Pet.Species, stage: Stage, mood: Pet.Mood, pose: Pose, frame: Int, facing: Int, blink: Bool, wear: String?) -> Grid {
        var g = Grid()
        let k = [0.62, 0.76, 0.88, 1.0][stage.rawValue]
        let baby = (1.0 - k) / 0.38          // 1 for a baby, 0 grown up: babies get big heads and stubby legs
        let ground = 30.4
        let droop = [.hungry, .bored, .tired].contains(mood) ? 1.0 : 0
        let step = pose == .walk ? frame % 4 : 0
        let bob = pose == .walk && step % 2 == 1 ? 1.0 : pose == .idle && frame % 4 == 2 ? 0.5 : 0
        let darkLimb = s == .panda ? patch : shade, limb = s == .panda ? patch : body
        var eyeAt = (x: 0.0, y: 0.0), noseAt = (x: 0.0, y: 0.0), mouthAt = (x: 0.0, y: 0.0), headTop = 0.0, neck = (x: 0.0, y: 0.0)

        if s == .penguin {
            let rx = 4.6 * k + 1.2, ry = 6.6 * k + 1.4 - (pose == .sleep ? 2.5 : 0)
            let waddle = pose == .walk ? [0.0, 0.6, 0.0, -0.6][step] : 0
            let cx = 15.5 + waddle, cy = ground - ry - (pose == .sleep ? 0 : 1.2) - bob
            if pose != .sleep {
                g.ellipse(cx - 1.2 + (step == 1 ? 0.8 : 0), ground - 0.7, 1.9 * k + 0.4, 0.9, accent)
                g.ellipse(cx + 1.6 + (step == 3 ? 0.8 : 0), ground - 0.7, 1.9 * k + 0.4, 0.9, accent)
            }
            g.ellipse(cx, cy, rx, ry, body)
            g.tri((cx + rx - 0.2, cy - ry * 0.52), (cx + rx + 2.4 * k + 0.6, cy - ry * 0.42), (cx + rx - 0.2, cy - ry * 0.3), accent)
            let flap = pose == .cheer ? -2.0 : step % 2 == 1 ? -0.6 : 0
            g.ellipse(cx - rx * 0.35, cy + 0.5 + flap, 1.4 * k + 0.4, 3.4 * k + 0.4, shade)
            g.outline()
            shadeFur(&g, cy, ry)
            g.ellipse(cx + rx * 0.35, cy + ry * 0.18, rx * 0.62, ry * 0.72, belly, over: fur)
            eyeAt = (cx + rx * 0.35, cy - ry * 0.5); noseAt = (cx + rx + 1, cy - ry * 0.42); mouthAt = (cx + rx, cy - ry * 0.3)
            headTop = cy - ry; neck = (cx, cy - ry * 0.15)
        } else if s == .frog {
            let rx = 5.0 * k + 1.3, ry = 3.9 * k + 1.1
            let hop = pose == .walk ? [0.0, 2.0, 3.0, 1.0][step] : pose == .cheer ? 2.0 : 0
            let cx = 15.0, cy = ground - ry - 1.0 - hop
            g.ellipse(cx + rx * 0.05, cy - ry * 0.9, 1.9 * k + 0.5, 1.8 * k + 0.5, shade)                    // far eye bump
            g.ellipse(cx - rx * 0.5, cy + ry * 0.4, 3.0 * k + 0.7, 2.3 * k + 0.6, shade)                     // folded back leg
            g.ellipse(cx - rx * 0.1, ground - 0.9 - hop * 0.2, 2.4 * k + 0.5, 0.95, shade)                   // its foot
            g.ellipse(cx, cy, rx, ry, body)
            g.ellipse(cx + rx * 0.45, cy - ry * 0.85, 2.3 * k + 0.6, 2.2 * k + 0.6, body)                    // near eye bump
            if pose != .sleep { g.ellipse(cx + rx * 0.62, ground - 1.6 - hop * 0.4, 0.9 * k + 0.45, 1.9 * k + 0.4, body) }   // front leg
            g.outline()
            shadeFur(&g, cy, ry)
            g.ellipse(cx + rx * 0.25, cy + ry * 0.55, rx * 0.6, ry * 0.42, belly, over: fur)
            eyeAt = (cx + rx * 0.45 - 0.5, cy - ry * 0.95); noseAt = (cx + rx - 0.6, cy - ry * 0.2); mouthAt = (cx + rx * 0.55, cy + ry * 0.1)
            headTop = cy - ry * 0.85 - 2.2 * k; neck = (cx + rx * 0.2, cy - ry * 0.3)
        } else {
            // Four-legged: body, head at the front, legs, tail at the back.
            var brx = 6.9 * k + 0.4, bry = 4.0 * k + 0.6
            if [.bunny, .bear, .panda].contains(s) { bry += 0.7 * k }
            if [.cat, .fox, .dog].contains(s) { brx += 0.5 * k }
            let legH = (pose == .sit ? 1.5 : 3.6 * k + 0.4 - baby * 0.8)
            let lying = pose == .sleep
            var bx = 14.0, by = ground - legH - bry + 0.9 - bob
            if lying { by = ground - bry + 0.4; bry -= 0.6 }
            let hr = 3.9 * k + 1.1 + baby * 1.5
            var hx = bx + brx * 0.78, hy = by - bry * 0.75 - hr * 0.35
            if pose == .eat { hx += 1.2; hy += 3.2 + (frame % 2 == 0 ? 0.6 : 0) }
            if lying { hx = bx + brx * 0.9; hy = ground - hr + 0.6 }
            if pose == .sit { hy -= 0.8; by += 0.6 }
            if pose == .cheer { hy -= 1.2 }
            let snout: (x: Double, y: Double, rx: Double, ry: Double)? = switch s {
            case .dog: (hx + hr * 0.82, hy + hr * 0.32, 2.2 * k + 0.7, 1.6 * k + 0.5)
            case .fox: (hx + hr * 0.9, hy + hr * 0.36, 2.8 * k + 0.6, 1.3 * k + 0.5)
            case .bear, .panda: (hx + hr * 0.78, hy + hr * 0.35, 1.8 * k + 0.6, 1.4 * k + 0.5)
            default: nil
            }
            let top = hy - hr * 0.92
            // Far ear and far legs first, a shade darker, for depth.
            switch s {
            case .cat, .fox:
                let h = (s == .fox ? 4.6 : 3.4) * k + 0.6
                g.tri((hx - hr * 0.55, top - h + droop), (hx - hr * 0.95, top + 1.6), (hx - hr * 0.15, top + 0.9), shade)
            case .bunny: g.ellipse(hx - hr * 0.7, top - 3.4 * k + droop * 1.5, 1.2 * k + 0.5, 4.2 * k + 0.4, shade)
            case .bear, .panda: g.ellipse(hx - hr * 0.7, top + 0.6, 1.6 * k + 0.5, 1.6 * k + 0.5, darkLimb)
            default: break
            }
            func leg(_ x: Double, _ c: UInt8, _ shift: Double, _ lift: Double) {
                guard !lying else { return }
                let top = by + bry * 0.2, w = 0.9 * k + 0.55
                for y in Int(top)...Int(ground - 0.5 - lift) { for x0 in Int((x + shift - w).rounded())...Int((x + shift + w - 0.01).rounded(.down)) { g[x0, y] = c } }
            }
            let back1 = bx - brx * 0.55, back2 = bx - brx * 0.2, front1 = bx + brx * 0.38, front2 = bx + brx * 0.7
            // Diagonal pairs swing together when walking.
            let swing: [(Double, Double)] = [(0, 0), (1, 1), (0, 0), (-1, 0)]
            let (aS, aL) = step == 1 ? (0.8, 1.0) : step == 3 ? (-0.8, 0) : (0, 0)
            let (bS, bL) = step == 3 ? (0.8, 1.0) : step == 1 ? (-0.8, 0) : (0, 0)
            _ = swing
            if pose != .sit { leg(back2, darkLimb, bS, bL) }
            leg(front2, darkLimb, aS, aL)
            // Tail
            let tailX = bx - brx + 0.6, tailY = by - bry * 0.35
            let wag = (pose == .walk || pose == .cheer || mood == .ecstatic) && frame % 2 == 1 ? 1.0 : 0
            switch s {
            case .dog:
                for (i, d) in [(0.0, 0.0), (-1.0, -1.4), (-1.4 - wag * 0.6, -2.9), (-1.2 - wag, -4.2)].enumerated() {
                    g.ellipse(tailX + d.0, tailY + d.1 + droop * Double(i), 0.95, 0.95, shade)
                }
            case .cat:
                for d in [(0.0, 0.5), (-1.3, -0.6), (-2.0, -2.2), (-2.0 + wag * 0.5, -3.9), (-1.2 + wag, -5.3)] {
                    g.ellipse(tailX + d.0, tailY + d.1 + droop * 2, 1.0, 1.0, shade)
                }
            case .fox:
                g.ellipse(tailX - 2.2, tailY - 0.6 - wag * 0.5 + droop, 3.0 * k + 0.6, 2.0 * k + 0.6, body)
            case .bunny: g.ellipse(tailX - 0.2, tailY + 0.4, 1.6 * k + 0.4, 1.6 * k + 0.4, white)
            case .bear, .panda: g.ellipse(tailX, tailY + 0.3, 1.1, 1.1, darkLimb)
            default: break
            }
            g.ellipse(bx, by, brx, bry, body)
            if pose == .sit { g.ellipse(bx - brx * 0.5, ground - 1.6, 2.2 * k + 0.6, 1.4, body) }   // haunch on the ground
            g.ellipse(hx, hy, hr, hr * 0.92, body)
            if let sn = snout { g.ellipse(sn.x, sn.y, sn.rx, sn.ry, s == .panda ? white : body) }
            if pose != .sit { leg(back1, limb, aS, aL) }
            leg(front1, limb, bS, bL)
            if pose == .cheer && !lying {   // a little bounce of joy: front paws up
                g.ellipse(front1 + 0.8, by - 0.5, 1.1, 1.6, limb)
            }
            switch s {   // near ear
            case .cat, .fox:
                let h = (s == .fox ? 4.6 : 3.4) * k + 0.6
                g.tri((hx - hr * 0.1, top - h + droop), (hx - hr * 0.55, top + 1.4), (hx + hr * 0.3, top + 1.0), body)
            case .bunny: g.ellipse(hx - hr * 0.3, top - 3.8 * k + droop * 1.5, 1.3 * k + 0.5, 4.6 * k + 0.4, body)
            case .bear, .panda: g.ellipse(hx - hr * 0.35, top + 0.4, 1.8 * k + 0.5, 1.8 * k + 0.5, s == .panda ? patch : body)
            default: break
            }
            if s == .dog { g.ellipse(hx - hr * 0.42, hy + 0.3 + droop * 0.6, 1.4 * k + 0.6, 2.9 * k + 0.6, shade) }   // floppy ear over the head
            g.outline()
            shadeFur(&g, by, bry)
            if s == .dog { g.ellipse(hx - hr * 0.42, hy + 0.3 + droop * 0.6, 1.4 * k + 0.6, 2.9 * k + 0.6, shade) }
            g.ellipse(bx + brx * 0.1, by + bry * 0.55, brx * 0.6, bry * 0.4, s == .panda ? body : belly, over: fur)
            if s == .panda { g.ellipse(bx + brx * 0.45, by - bry * 0.1, brx * 0.22, bry * 1.1, patch, over: fur) }   // the black shoulder band
            if s == .fox {
                g.ellipse(tailX - 3.9, tailY - 0.8 - wag * 0.5 + droop, 1.4 * k + 0.4, 1.4 * k + 0.4, white, over: fur)
                if let sn = snout { g.ellipse(sn.x - 0.6, sn.y + 0.6, sn.rx, sn.ry * 0.8, white, over: fur) }
            }
            switch s {   // inner ears
            case .cat: g.tri((hx - hr * 0.1, top - 3.4 * k + 1.8 + droop), (hx - hr * 0.35, top + 1.0), (hx + hr * 0.12, top + 0.8), pink, over: fur)
            case .fox: g.tri((hx - hr * 0.1, top - 4.6 * k + 1.2 + droop), (hx - hr * 0.3, top - 0.6), (hx + hr * 0.05, top - 0.8), patch, over: fur)
            case .bunny: g.ellipse(hx - hr * 0.3, top - 3.6 * k + droop * 1.5, 0.55, 3.4 * k, pink, over: fur)
            default: break
            }
            eyeAt = (hx + hr * 0.3, hy - hr * 0.18)
            let tip = snout.map { ($0.x + $0.rx - 0.7, $0.y - $0.ry * 0.5) } ?? (hx + hr - 0.6, hy + hr * 0.05)
            noseAt = tip
            mouthAt = snout.map { ($0.x + $0.rx * 0.2, $0.y + $0.ry * 0.5) } ?? (hx + hr * 0.65, hy + hr * 0.42)
            headTop = top; neck = (hx - hr * 0.35, hy + hr * 0.55)
            if s == .panda { g.ellipse(eyeAt.x, eyeAt.y + 0.5, 1.8 * k + 0.5, 2.0 * k + 0.6, patch, over: fur) }
        }

        // Face: one eye (we see them side on), nose, mouth, a rosy cheek.
        let ex = Int(eyeAt.x.rounded(.down)), ey = Int(eyeAt.y.rounded(.down))
        let eh = stage == .baby || stage == .kid ? 3 : 2
        let eyeC = s == .panda ? white : eye
        let mix2: UInt8 = s == .panda ? eye : blue
        let closed = pose == .sleep || mood == .sleeping
        if s == .frog && !closed { g.ellipse(eyeAt.x + 1, eyeAt.y + 1, 1.9, 1.9, white) }
        if closed {
            g.dot(ex - 1, ey + 1, eyeC); g.dot(ex, ey + 2, eyeC); g.dot(ex + 1, ey + 2, eyeC); g.dot(ex + 2, ey + 1, eyeC)
        } else if blink {
            g.dot(ex, ey + eh - 1, eyeC); g.dot(ex + 1, ey + eh - 1, eyeC)
        } else if mood == .ecstatic || pose == .cheer {
            g.dot(ex - 1, ey + 1, eyeC); g.dot(ex, ey, eyeC); g.dot(ex + 1, ey, eyeC); g.dot(ex + 2, ey + 1, eyeC)
        } else {
            for dy in 0..<eh { g.dot(ex, ey + dy, eyeC); g.dot(ex + 1, ey + dy, eyeC) }
            g.dot(ex + 1, ey, s == .panda ? eye : white)
            if eh == 3 && s != .panda { g.dot(ex, ey + 2, mix2) }   // a second, softer glint
            if mood == .tired { g.dot(ex, ey, s == .panda ? patch : shade); g.dot(ex + 1, ey, s == .panda ? patch : shade) }
            if mood == .bored || mood == .hungry { g.dot(ex - 1, ey - 1, line); g.dot(ex, ey - 2, line) }   // worried brow
        }
        if mood == .bored, !closed { g.dot(ex + 1, ey + eh, blue); g.dot(ex + 1, ey + eh + 1, blue) }
        if !closed && s != .penguin { g.dot(ex - 1, ey + eh, pink); if stage.rawValue >= 2 { g.dot(ex - 2, ey + eh, pink) } }
        let nx = Int(noseAt.x.rounded(.down)), ny = Int(noseAt.y.rounded(.down))
        switch s {
        case .penguin, .frog: break
        case .cat, .bunny: g.dot(nx, ny, pink)
        default: g.dot(nx, ny, line); g.dot(nx - 1, ny, line)
        }
        let mx = Int(mouthAt.x.rounded(.down)), my = Int(mouthAt.y.rounded(.down))
        if pose == .eat || pose == .cheer || mood == .ecstatic {
            if pose != .eat || frame % 2 == 0 { g.dot(mx, my, mouth); g.dot(mx + 1, my, mouth); g.dot(mx, my + 1, pink) } else { g.dot(mx, my, line); g.dot(mx + 1, my, line) }
        } else if closed {
            g.dot(mx + 1, my, line)
        } else if [.hungry, .bored, .dirty].contains(mood) {
            g.dot(mx - 1, my + 1, line); g.dot(mx, my, line); g.dot(mx + 1, my + 1, line)
        } else if s == .frog {
            for x in (mx - 3)...(mx + 1) { g.dot(x, my, line) }
            g.dot(mx + 2, my - 1, line)
        } else {
            g.dot(mx - 1, my, line); g.dot(mx, my + 1, line); g.dot(mx + 1, my, line)
        }
        if mood == .dirty {
            for (dx, dy) in [(-5.0, 2.0), (-1.0, -1.0), (3.0, 3.0)] {
                g.ellipse(neck.x + dx + 0.5, neck.y + dy + 2.5, 1.1, 0.9, dirt, over: fur.union([belly]))
            }
        }

        // Wardrobe, in pixels, sitting on the head
        if let wear, pose != .sleep {
            let t = Int(headTop.rounded()), hx = Int((eyeAt.x - 2).rounded())
            switch wear {
            case "bow": g.stamp(["rr.rr", ".rrr.", "rr.rr"], hx - 4, t)
            case "flower": g.stamp([".p.", "pyp", ".p."], hx - 3, t - 1)
            case "star": g.stamp([".y.", "yyy", ".y."], hx + 1, t - 1)
            case "crown": g.stamp(["y.y.y", "yyyyy", "yryry"], hx - 2, t - 3)
            case "cap": g.stamp([".bbbb..", "bbbbbbbb"], hx - 3, t - 1)
            case "partyhat": g.stamp(["..y..", "..p..", ".pbp.", ".bpb.", "pbpbp"], hx - 2, t - 5)
            case "tophat": g.stamp([".kkk.", ".kkk.", ".rrr.", "kkkkk"], hx - 2, t - 4)
            case "glasses": g.stamp(["kkkk", "k..k", "kkkk"], ex - 1, ey - (eh == 3 ? 0 : 1)); g.dot(ex - 2, ey, line); g.dot(ex - 3, ey, line)
            case "scarf":
                let r = Int(neck.y.rounded())
                for x in 0..<n { for y in r...(r + 1) where [body, shade, light, belly, white].contains(g[x, y]) && abs(Double(x) - neck.x) < 3.5 { g[x, y] = red } }
                g.stamp(["r", "r"], Int(neck.x) - 2, r + 2)
            default: break
            }
        }
        return g
    }

    /// Darker underneath and on the far edge, a bright rim on top.
    private static func shadeFur(_ g: inout Grid, _ cy: Double, _ ry: Double) {
        for y in 0..<n { for x in 0..<n where g[x, y] == body {
            let below = (Double(y) + 0.5 - cy) / ry
            if g[x, y + 1] == rim && below > 0.3 { g[x, y] = deep }
            else if below > 0.45 || (g[x + 1, y] == rim && below > -0.2) || (g[x, y + 1] == rim && below > -0.3) { g[x, y] = shade }
            else if g[x, y - 1] == rim || (g[x, y - 2] == rim && (x + y) % 2 == 0) { g[x, y] = light }   // bright top, dithered
        } }
        // Feet and paws one tone darker at the bottom
        for y in 0..<n { for x in 0..<n where g[x, y] == shade && g[x, y + 1] == rim && (y > n - 4) { g[x, y] = deep } }
    }

    /// The egg: wobbles, and cracks a little more with every warming tap.
    static func egg(_ s: Pet.Species, taps: Int, frame: Int) -> Grid {
        var g = Grid()
        let wobble = [0.0, 0.6, 0.0, -0.6][frame % 4]
        g.ellipse(16 + wobble, 20.5, 6.6, 8.4, shell)
        g.outline()
        for y in 0..<n { for x in 0..<n where g[x, y] == shell && (g[x + 1, y + 1] == rim || y > 24) { g[x, y] = shellShade } }
        for (x, y, r) in [(13.5, 17.0, 1.6), (18.5, 21.0, 1.9), (14.0, 24.5, 1.3), (18.0, 14.5, 1.1)] {
            g.ellipse(x + wobble, y, r, r * 0.9, body, over: [shell, shellShade])
        }
        g.ellipse(13.6 + wobble, 15.5, 1.0, 1.6, white, over: [shell])
        let crack: [(Int, Int)] = [(12, 18), (13, 19), (14, 18), (15, 19), (16, 18), (17, 19), (18, 18), (19, 19), (20, 18), (15, 17), (17, 20)]
        for (x, y) in crack.prefix(min(taps * 2, crack.count)) { g[x + Int(wobble.rounded()), y] = line }
        return g
    }
}

/// Draws one pet (or its egg) crisp, pixel by pixel. Everything about a pet's look goes through here, app and widget alike.
struct PetArt: View {
    let species: Pet.Species
    let colour: Int
    var stage: PixelPet.Stage = .adult
    var mood: Pet.Mood = .happy
    var pose: PixelPet.Pose = .idle
    var frame = 0
    var facing = 0
    var blink = false
    var wear: String?
    var egg: Int?                    // taps so far: draws the egg instead

    init(species: Pet.Species, colour: Int, stage: PixelPet.Stage = .adult, mood: Pet.Mood = .happy, pose: PixelPet.Pose = .idle,
         frame: Int = 0, facing: Int = 0, blink: Bool = false, wear: String? = nil, egg: Int? = nil) {
        self.species = species; self.colour = colour; self.stage = stage; self.mood = mood; self.pose = pose
        self.frame = frame; self.facing = facing; self.blink = blink; self.wear = wear; self.egg = egg
    }

    init(_ p: Pet, pose: PixelPet.Pose = .idle, frame: Int = 0, facing: Int = 0, blink: Bool = false) {
        self.init(species: p.species, colour: p.colour, stage: .of(level: PetRules.level(p.xp)), mood: PetRules.mood(p), pose: pose,
                  frame: frame, facing: facing, blink: blink, wear: p.wear, egg: p.egg.map { $0.values.reduce(0, +) })
    }

    var body: some View {
        let g = egg.map { PixelPet.egg(species, taps: $0, frame: frame) }
            ?? PixelPet.sprite(species, stage: stage, mood: mood, pose: pose, frame: frame, facing: abs(facing), blink: blink, wear: wear)
        Group {
            if let img = PixelPet.image(g, PixelPet.palette(species, colour), mirrored: facing < 0) {
                Image(decorative: img, scale: 1).resizable().interpolation(.none).antialiased(false)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The pet's little world, in the same chunky pixels: sky for the time of day, drifting clouds or stars,
/// hills, grass with flowers, a bed on the left and a food bowl on the right.
struct PixelScene: View {
    var night: Bool
    var time: Double = 0             // seconds, for drifting clouds and twinkling stars
    var bed = true
    var bowl: Bool = true
    var bowlFull = false
    var nests: [CGFloat] = []        // straw nests (eggs), as fractions across
    var pixel: CGFloat = 5

    static let groundRows = 10

    var body: some View {
        Canvas { ctx, size in
            let P = pixel, cols = Int(ceil(size.width / P)), rows = Int(ceil(size.height / P))
            let ground = rows - Self.groundRows
            func px(_ x: Int, _ y: Int, _ c: UInt32, w: Int = 1, h: Int = 1) {
                ctx.fill(Path(CGRect(x: CGFloat(x) * P, y: CGFloat(y) * P, width: CGFloat(w) * P + 0.3, height: CGFloat(h) * P + 0.3)), with: .color(PixelPet.hex(c)))
            }
            // Sky in bands
            let sky: [UInt32] = night ? [0x12143A, 0x171A44, 0x1C1F4A, 0x22265A, 0x292D64, 0x31356D] : [0x74C0F4, 0x84C9F6, 0x96D1F8, 0xA9DAF9, 0xBDE4FA, 0xD2EDFB]
            for y in 0..<ground {   // bands, dithered where they meet
                let f = Double(y) / Double(max(ground, 1)) * 6, b = min(5, Int(f))
                px(0, y, sky[b], w: cols)
                if f - Double(b) > 0.8 && b < 5 { for x in stride(from: y % 2, to: cols, by: 2) { px(x, y, sky[b + 1]) } }
            }
            if night {
                for i in 0..<26 {
                    let x = (i * 37 + 11) % cols, y = (i * 23 + 5) % max(ground - 12, 1)
                    let twinkle = Int(time * 1.7 + Double(i)) % 5 == 0
                    px(x, y, twinkle ? 0x8A8FC9 : 0xFFF6C8)
                    if i % 6 == 0 && !twinkle { px(x - 1, y, 0x6A70B0); px(x + 1, y, 0x6A70B0) }
                }
                // Moon
                let mx = cols - 9, my = 13
                for y in -4...4 { for x in -4...4 where x * x + y * y <= 17 { px(mx + x, my + y, (x - 1) * (x - 1) + (y + 1) * (y + 1) <= 6 && x > 0 ? 0x31356D : 0xFFF3C4) } }
            } else {
                let sx = cols - 9, sy = 13
                for y in -5...5 { for x in -5...5 where x * x + y * y <= 28 { px(sx + x, sy + y, x * x + y * y <= 10 ? 0xFFF1A0 : 0xFFD35A) } }
                let cloud = ["..xxx....", ".xxxxxx..", "xxxxxxxxx", ".xxxxxxx."]
                for (i, base) in [(4, 4), (30, 10), (52, 3)].enumerated() {
                    let drift = Int((time * (0.6 + Double(i) * 0.25)).truncatingRemainder(dividingBy: Double(cols + 12)))
                    let x0 = (base.0 + drift) % (cols + 12) - 10
                    for (j, row) in cloud.enumerated() { for (k, ch) in row.enumerated() where ch == "x" { px(x0 + k, base.1 + j, j == 3 ? 0xE4F1FA : 0xFFFFFF) } }
                }
            }
            // Hills
            for x in 0..<cols {
                let h = 5 + Int(3 * sin(Double(x) * 0.18) + 2 * sin(Double(x) * 0.07 + 1))
                px(x, ground - h, night ? 0x2B4A44 : 0x93D08A, h: h)
            }
            // Grass and earth
            px(0, ground, night ? 0x3C7A4C : 0x5BBF6A, w: cols)
            px(0, ground + 1, night ? 0x2F6640 : 0x4AA75A, w: cols)
            px(0, ground + 2, night ? 0x4E3726 : 0xA0693F, w: cols, h: Self.groundRows - 2)
            for x in stride(from: 1, to: cols, by: 3) {
                px(x, ground + 3 + (x * 7) % 5, night ? 0x3E2B1E : 0x8A5A3C)
                if x % 4 == 1 { px(x, ground - 1, night ? 0x3C7A4C : 0x5BBF6A) }
            }
            for (i, x) in [6, 19, 41, 47, 63].enumerated() where x < cols {
                px(x, ground - 2, [0xF28CAB, 0xF7C948, 0xFFFFFF][i % 3]); px(x, ground - 1, 0x4AA75A)
            }
            // Bed: a basket with a pillow
            if bed {
                let bx = Int(Double(cols) * 0.18) - 7
                px(bx, ground - 3, 0x7A4A2A, w: 15, h: 3); px(bx + 1, ground - 4, 0x9C6438, w: 13); px(bx - 1, ground - 3, 0x5E3820, h: 3); px(bx + 15, ground - 3, 0x5E3820, h: 3)
                px(bx + 2, ground - 5, 0xF6C9D6, w: 5, h: 2)
            }
            if bowl {
                let wx = Int(Double(cols) * 0.82) - 4
                px(wx, ground - 2, 0x3E6FD8, w: 9, h: 2); px(wx + 1, ground - 1, 0x2C55AE, w: 7); px(wx, ground - 2, 0x6F95E6, w: 9)
                if bowlFull { px(wx + 1, ground - 3, 0xD9A066, w: 7); px(wx + 2, ground - 4, 0xC98A4C, w: 5) }
            }
            for f in nests {
                let nx = Int(Double(cols) * Double(f)) - 9
                for i in 0..<18 { px(nx + i, ground - 2 - (i % 3 == 0 ? 1 : 0), i % 2 == 0 ? 0xD9B45A : 0xB88A3A) }
                px(nx + 1, ground - 1, 0x9C7430, w: 16)
            }
        }
        .accessibilityHidden(true)
    }
}
