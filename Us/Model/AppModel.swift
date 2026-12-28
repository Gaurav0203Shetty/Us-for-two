import SwiftUI
import UserNotifications
import CoreLocation

/// What one person shares. Mine is written by this phone; the partner's arrives through Sync.
struct PersonState: Codable, Equatable {
    var name = ""                    // typed at setup; the partner learns it through sync
    var facetime = ""                // own phone number or Apple ID email, so the other phone can call it
    var pronouns = ""
    var callAnswers: [String: String] = [:]   // event id → accepted | declined, for the partner's call requests
    var timeZone = TimeZone.current.identifier
    var city = ""
    var tempC: Int?
    var status: Status?
    var sharingUntil: Date?          // location sharing end; nil = not sharing
    var paused = false               // "Pause all sharing"
    var location: Coord?             // only set while sharing
    var sleepStart = 23 * 60
    var wakeTime = 7 * 60
    var upAt: Date?                  // "Lumos" moment
    var homeAt: Date?                // "Mischief managed" moment
    var askedAt: Date?               // this person asked the other to share
    var tap: Tap?
    var snap: Snap?
    var trip: SharedTrip?
    var shares = Shares()
    var holding: Date?               // thumb on the Hold circle right now
    var checkIns: [CheckIn] = []     // newest last, about a month

    var isSharing: Bool { !paused && (sharingUntil ?? .distantPast) > .now }
}

struct CheckIn: Codable, Equatable {
    var at = Date.now
    var feeling: String
    var need: String?

    static let feelings = ["😊 Happy", "😌 Calm", "🥰 Loved", "🤩 Excited", "😴 Tired", "😢 Sad", "🥺 Lonely", "😟 Anxious",
                           "😤 Stressed", "😠 Angry", "🫠 Overwhelmed", "🤒 Unwell", "😏 Horny", "😈 Kinky"]
    static let needs = ["💬 Talk", "📞 A call", "🎈 Distract me", "🤗 Reassurance", "🌙 Space"]

    var line: String { feeling + (need.map { " · needs \($0)" } ?? "") }
}

struct Coord: Codable, Equatable { var lat: Double; var lon: Double }

struct Status: Codable, Equatable {
    enum Kind: String, Codable { case free, busy, custom }
    var kind: Kind
    var text: String
    var until: Date?                 // nil = "Not sure" (clears at sleep window)
    var then: String = "Busy"        // Busy | Clear | Ask me
    var auto: Bool? = nil            // set by a place or the calendar, not by hand
}

/// Status from saved places (opt-in). Entering sets "At <place>", leaving clears it.
/// A status the person set by hand always wins.
enum Presence {
    static func enter(_ s: Status?, _ place: String) -> Status? {
        guard s == nil || s?.auto == true else { return s }
        return Status(kind: .custom, text: "At \(place)", until: nil, then: "Clear", auto: true)
    }
    static func exit(_ s: Status?, _ place: String) -> Status? {
        s?.auto == true && s?.text == "At \(place)" ? nil : s
    }
}

struct Tap: Codable, Equatable { var text: String; var at: Date }
struct Snap: Codable, Equatable { var imageFile: String; var caption: String; var at: Date }
struct SharedTrip: Codable, Equatable {
    var line: String
    var destination: String
    var arrival: Date
    var lat: Double? = nil           // their GPS during the shared trip, never stored afterwards
    var lon: Double? = nil
    // For the Oracle trip watcher's delay alerts: the last ride leg.
    var tripId: String? = nil
    var fromStopId: String? = nil
    var toStopId: String? = nil
}

struct Shares: Codable, Equatable {
    var location = false, status = true, gotHome = true, trips = false
    var calendarTitles = true        // false = "Busy only"; titles show by default, each of you can hide yours in Settings
}

struct LogEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var at: Date
    var text: String
    var quiet = false                // grey dot (pause), else person colour
}

struct Message: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, voice, photo, video, tap, line }
    var id = UUID()
    var from: Person
    var at = Date.now
    var kind: Kind
    var text = ""
    var file: String?                // local file name in the app group (voice, photo, video)
    var seconds: Int?                // voice length
    var readAt: Date?
    var replyTo: UUID?               // the message this one answers
    var hearts: [Person]?            // build 7 ❤️s; new reactions go in `reacts`
    var reacts: [String: String]?    // Person.rawValue → emoji
    var pinned: Bool?
    var round: Bool?                 // video message (selfie, shown as a circle)

    /// Everyone's reaction, old ❤️s included, one emoji per person.
    var reactions: [String: String] {
        var r = reacts ?? [:]
        for p in hearts ?? [] where r[p.rawValue] == nil { r[p.rawValue] = "❤️" }
        return r
    }

    /// One line for reply quotes.
    var preview: String {
        switch kind {
        case .voice: "🎤 Voice message"
        case .photo: "📷 Photo"
        case .video: round == true ? "🎥 Video message" : "🎥 Video"
        default: text
        }
    }
}

/// A note or scribble placed anywhere on the shared thought board.
struct Thought: Codable, Identifiable, Equatable {
    var id = UUID()
    var from: Person
    var at = Date.now
    var text = ""
    var ink: Data?                       // PKDrawing for scribbles
    var x: Double
    var y: Double
    var reactions: [String: String] = [:]   // Person.rawValue → emoji
}

/// A place one of you wants to go to together, usually in the other's city.
struct Spot: Codable, Identifiable, Equatable {
    var id = UUID()
    var from: Person
    var at = Date.now
    var name: String
    var address = ""
    var note = ""
    var lat: Double
    var lon: Double
    var done = false
}

/// A turn-based game. `cells`/`extra`/`flips` mean different things per kind (see GameRules).
struct Game: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case ticTacToe, connectFour, dots, memory, trivia, wordGuess, wouldYouRather, rps
        var id: Self { self }
    }
    var id = UUID()
    var kind: Kind
    var from: Person
    var at = Date.now
    var turn: Person
    var cells: [Int]
    var extra: [Int] = []
    var flips: [Int] = []
    var answers: [String: [Int]] = [:]   // trivia: Person.rawValue → picks
    var winner: String?                  // Person.rawValue or "draw"
}

struct Memory: Codable, Identifiable, Equatable {
    var id = UUID()
    var owner: Person
    var date: Date
    var note: String
    var file: String? = nil          // photo in the app group container
}

/// A note for the other person's jar; they open one a day.
struct LoveNote: Codable, Identifiable, Equatable {
    var id = UUID()
    var from: Person
    var at = Date.now
    var text: String
    var openedAt: Date?
}

struct Todo: Codable, Identifiable, Equatable {
    var id = UUID()
    var from: Person
    var at = Date.now
    var list: String
    var text: String
    var who: String?                 // Person.rawValue, "both", or nil
    var doneBy: Person?
    var doneAt: Date?
}

/// Private entries stay on this phone; shared ones sync.
struct JournalEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var from: Person
    var at = Date.now
    var mood: String
    var prompt: String?
    var text: String
    var shared: Bool
    var hearts: [String]?            // Person.rawValue
}

/// A long-distance date you've done together.
struct DateDone: Codable, Identifiable, Equatable {
    var id = UUID()
    var from: Person
    var at = Date.now
    var idea: String
}

/// Pair-level data both phones see.
struct PairState: Codable, Equatable {
    var visitDate: Date?
    var lastTogether: String? = "August"
}

@MainActor final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var me: PersonState { didSet { save() } }
    @Published var partner: PersonState { didSet { save() } }
    @Published var pair: PairState { didSet { save() } }
    @Published var log: [LogEntry] { didSet { save() } }
    @Published var events: [Event] { didSet { save() } }
    @Published var messages: [Message] { didSet { Store.save(messages.suffix(500), "messages") } }
    @Published var memories: [Memory] { didSet { Store.save(memories, "memories") } }
    @Published var board: [Thought] { didSet { Store.save(board, "board") } }
    @Published var spots: [Spot] { didSet { Store.save(spots, "spots") } }
    @Published var games: [Game] { didSet { Store.save(games, "games") } }
    @Published var answers: [String: String] { didSet { Store.save(answers, "answers") } }   // my answers by day
    @Published var notes: [LoveNote] { didSet { Store.save(notes, "notes") } }
    @Published var todos: [Todo] { didSet { Store.save(todos, "todos") } }
    @Published var journal: [JournalEntry] { didSet { Store.save(journal, "journal") } }
    @Published var datesDone: [DateDone] { didSet { Store.save(datesDone, "datesDone") } }
    @Published var pets: [Pet] { didSet { Store.save(pets, "pets"); WidgetBridge.reload() } }   // at home
    @Published var forest: [Pet] { didSet { Store.save(forest, "forest") } }                      // gone to live in the forest
    @Published var toast: Toast?
    @Published var lastTapSent: Date?

    struct Toast: Equatable {
        var text: String
        var undo: (() -> Void)? = nil
        static func == (a: Toast, b: Toast) -> Bool { a.text == b.text }
    }

    /// Read live: joining someone's code switches this phone to the other role mid-session.
    var who: Person { Person.me }
    let taps = ["Missing you", "Thinking of you", "Remembering us", "Nox, goodnight", "Busy"]

    private init() {
        me = Store.load("me") ?? PersonState()
        partner = Store.load("partner") ?? (Sync.isConfigured ? PersonState() : .demo(for: Person.me.partner))
        pair = Store.load("pair") ?? PairState(visitDate: Calendar.current.date(byAdding: .day, value: 12, to: .now))
        log = (Store.load("log") ?? [LogEntry]()).filter { $0.at > .now.addingTimeInterval(-7 * 86400) }
        events = Store.load("events") ?? []
        messages = Store.load("messages") ?? []
        memories = Store.load("memories") ?? []
        board = Store.load("board") ?? []
        spots = Store.load("spots") ?? []
        games = Store.load("games") ?? []
        Store.defaults.removeObject(forKey: "drawing")   // left over from the removed Draw together
        answers = Store.load("answers") ?? [:]
        notes = Store.load("notes") ?? []
        todos = Store.load("todos") ?? []
        journal = Store.load("journal") ?? []
        datesDone = Store.load("datesDone") ?? []
        pets = Store.load("pets") ?? []
        forest = Store.load("forest") ?? []
        if !Sync.isConfigured && notes.isEmpty { notes = LoveNote.demo(from: Person.me.partner) }
        let d = UserDefaults.standard
        me.sleepStart = d.object(forKey: "sleepStart") as? Int ?? me.sleepStart
        me.wakeTime = d.object(forKey: "wakeTime") as? Int ?? me.wakeTime
    }

    private func save() {
        // Assigning `me` re-enters save() through didSet, so only write when it changed.
        let name = UserDefaults.standard.string(forKey: "myName") ?? "", pronouns = UserDefaults.standard.string(forKey: "myPronouns") ?? ""
        if me.name != name || me.pronouns != pronouns { me.name = name; me.pronouns = pronouns; return }
        for key in ["myName", "partnerName", "myPronouns", "partnerPronouns"] {   // widgets read names from the App Group
            Store.defaults.set(UserDefaults.standard.string(forKey: key), forKey: key)
        }
        Store.save(me, "me"); Store.save(partner, "partner"); Store.save(pair, "pair")
        Store.save(log, "log"); Store.save(events, "events")
        Sync.shared.push(me: me, pair: pair, events: events.filter { $0.owner == who })
        WidgetBridge.reload()
    }

    func record(_ text: String, quiet: Bool = false) { log.insert(LogEntry(at: .now, text: text, quiet: quiet), at: 0) }

    func show(_ text: String, undo: (() -> Void)? = nil) {
        toast = Toast(text: text, undo: undo)
        // Gone after 5 s, Undo included: notes shouldn't linger on the Us screen.
        Task { try? await Task.sleep(nanoseconds: 5_000_000_000); if toast?.text == text { toast = nil } }
    }

    // MARK: Actions

    func chatLine(_ text: String) { messages.append(Message(from: who, kind: .line, text: text)) }

    func sendMessage(_ m: Message) {
        messages.append(m)
        Sync.shared.sendMessage(m)
    }

    /// The other person's messages not yet seen here (local lines don't count).
    var unread: [Message] { messages.filter { $0.from != who && $0.readAt == nil && $0.kind != .line } }

    func markRead() {
        let ids = unread.map(\.id)
        guard !ids.isEmpty else { return }
        for i in messages.indices where messages[i].from != who && messages[i].readAt == nil { messages[i].readAt = .now }
        Sync.shared.markRead(ids)
    }

    /// Sets my reaction (nil takes it back); shown at once, the server copy follows.
    func react(_ id: UUID, _ emoji: String?) {
        guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
        var r = messages[i].reacts ?? [:]
        r[who.rawValue] = emoji
        messages[i].reacts = r
        messages[i].hearts?.removeAll { $0 == who }   // an old ❤️ is replaced, not shown twice
        Sync.shared.react(id, by: who, emoji)
        if let emoji, messages[i].from != who {
            let t = messages[i].preview
            Sync.shared.send(.other("msgreact", "\(emoji) to “\(t.count > 40 ? t.prefix(40) + "…" : t)”"))
        }
    }

    func pin(_ id: UUID, _ on: Bool) {
        guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[i].pinned = on ? true : nil
        Sync.shared.pin(id, on)
    }

    /// Good morning: "Lumos" on their Us screen, a message, and Asleep cleared.
    func sayGoodMorning() {
        me.upAt = .now
        if me.status?.text.hasPrefix("Asleep") == true { me.status = nil }
        sendMessage(Message(from: who, kind: .text, text: "Good morning ☀️"))
        record("Said good morning ☀️")
        show("Said good morning ☀️")
    }

    /// Goodnight: a message and "Asleep" until my wake-up time. Nothing is silenced.
    func sayGoodnight() {
        let w = SleepWindow(me)
        var cal = Calendar(identifier: .gregorian); cal.timeZone = w.zone
        var wake = cal.date(bySettingHour: me.wakeTime / 60, minute: me.wakeTime % 60, second: 0, of: .now)!
        if wake <= .now.addingTimeInterval(3600) { wake = cal.date(byAdding: .day, value: 1, to: wake)! }
        setStatus(Status(kind: .custom, text: "Asleep 🌙", until: wake, then: "Clear"))
        sendMessage(Message(from: who, kind: .text, text: "Goodnight 🌙"))
        show("Said goodnight 🌙")
    }

    #if !WIDGET
    /// FaceTime the other person on the number/email they shared. Returns false when they haven't shared one,
    /// so the button can say so instead of opening an empty FaceTime.
    @discardableResult func callPartner() -> Bool {
        let handle = partner.facetime.filter { !$0.isWhitespace }
        guard !handle.isEmpty, let url = URL(string: "facetime://\(handle.addingPercentEncoding(withAllowedCharacters: .urlUserAllowed) ?? handle)") else {
            return false
        }
        UIApplication.shared.open(url)
        return true
    }

    var noFaceTimeText: String { "\(who.partner.name) hasn’t added a FaceTime number yet. They can add it in Settings → Your FaceTime." }
    #endif

    func sendHeart() {
        Sync.shared.send(.heart)
        show("Sent ❤️")
    }

    /// Little taps: one every 10 minutes, undo for 30 s. "Busy" also sets status for an hour.
    func sendTap(_ text: String) {
        if let last = lastTapSent, Date.now.timeIntervalSince(last) < 600 { show("One tap every 10 minutes"); return }
        let before = me.tap
        me.tap = Tap(text: text, at: .now)
        lastTapSent = .now
        if text == "Busy" { setStatus(Status(kind: .busy, text: "Busy", until: .now.addingTimeInterval(3600))) }
        Sync.shared.send(.tap(text))
        sendMessage(Message(from: who, kind: .tap, text: text))
        show("Sent “\(text)”") { [weak self] in
            self?.me.tap = before; self?.lastTapSent = nil; self?.toast = nil; Sync.shared.unsend()
        }
    }

    // MARK: Video call requests: one person asks, the other accepts or declines.

    func requestCall(_ e: Event) {
        events.append(e)
        Sync.shared.send(.callRequest("\(e.title) · \(e.start.formatted(.dateTime.weekday().day().month().hour().minute()))"))
        show("Asked \(who.partner.name) for a video call")
    }

    func answerCall(_ e: Event, accept: Bool) {
        me.callAnswers[e.id.uuidString] = accept ? "accepted" : "declined"
        Sync.shared.send(.callAnswer(accept))
    }

    /// nil = waiting; "accepted" / "declined" once the other person answered.
    func answer(_ e: Event) -> String? {
        (e.owner == who ? partner : me).callAnswers[e.id.uuidString]
    }

    func enterPlace(_ name: String) {
        let s = Presence.enter(me.status, name)
        if s != me.status { me.status = s; record("Status: At \(name) (automatic)") }
    }

    func exitPlace(_ name: String) { me.status = Presence.exit(me.status, name) }

    func setStatus(_ s: Status?) {
        me.status = s
        if let s { record("Status: \(s.text)") }
    }

    func startSharing(until: Date, label: String) {
        me.sharingUntil = until
        me.paused = false
        me.shares.location = true
        LocationFeed.shared.start()
        record("Location shared \(label)")
    }

    func stopSharing() {
        if me.sharingUntil != nil, let start = log.first(where: { $0.text.hasPrefix("Location shared") })?.at {
            let mins = Int(Date.now.timeIntervalSince(start) / 60)
            record("Location stopped · shared \(mins >= 60 ? "\(mins / 60) h" : "\(mins) min")")
        }
        me.sharingUntil = nil
        me.location = nil
        me.shares.location = false
        LocationFeed.shared.stop()
    }

    func setPaused(_ on: Bool) {
        me.paused = on
        if on { me.location = nil; LocationFeed.shared.stop() } else if me.isSharing { LocationFeed.shared.start() }
        record(on ? "Paused all sharing" : "Resumed sharing", quiet: on)
    }

    func askToShare() {
        me.askedAt = .now
        Sync.shared.send(.ask)
    }

    func gotHome(automatic: Bool) {
        let before = me.homeAt
        me.homeAt = .now
        Sync.shared.send(.home)
        record("Got home 🏠\(automatic ? " (automatic)" : "")")
        show("Sent: I got home 🏠") { [weak self] in self?.undoHome(before) }
        if automatic { Notify.homeSent(to: who.partner) }   // A24: the sender always knows, with Undo
    }

    func undoHome(_ before: Date? = nil) {
        me.homeAt = before
        toast = nil
        Sync.shared.unsend()
    }

    // ponytail: nobody sets a sleep window any more; 23:00–07:00 defaults still clear "Not sure" overnight and shape "both free".
    /// Timed statuses run their "then"; "Not sure" clears overnight.
    func expireStatus() {
        guard let s = me.status else { return }
        if let until = s.until, until < .now {
            me.status = s.then == "Busy" ? Status(kind: .busy, text: "Busy", until: nil) : nil
        } else if s.until == nil, SleepWindow(me).contains(.now) {
            me.status = nil
        }
    }

    func unpair() {
        stopSharing()
        pair = PairState(visitDate: nil, lastTogether: nil)
        partner = PersonState()
        events.removeAll { $0.shared || $0.owner != who }
        // Everything the two of you made together goes with the pair (the server deletes its copy too).
        messages = []; memories = []; board = []; spots = []; games = []; answers = [:]
        notes = []; todos = []; journal = journal.filter { !$0.shared && $0.from == who }; datesDone = []; pets = []; forest = []
        Sync.shared.unpair()
        UserDefaults.standard.set(false, forKey: "setupDone")
    }

    func deleteMyData() {
        unpair()
        log = []
        events = []
        journal = []
        me = PersonState()
        for key in ["homeLat", "homeLon", "homeRadius", "gotHome", "tellUp", "myCode", "ticket", "myName", "myPronouns",
                    "partnerName", "partnerPronouns", "partnerNickname", "savedPlaces", "recentPlaces", "checkInReminder",
                    "nudgeMorning", "nudgeNight", "nudgeMorningAt", "nudgeNightAt", "lastHoldPush", "demoMode", "lockApp",
                    "jarOpenedDay", "lastJarPush", "lastTodoPush"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        // Photos, voice notes, snaps and scribbles kept on this phone.
        for folder in ["chat", "memories", "snaps"] { try? FileManager.default.removeItem(at: SnapFiles.url(folder)) }
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}

/// Sleep window in a person's own time zone. Handles windows that cross midnight.
struct SleepWindow {
    let start: Int, end: Int, zone: TimeZone

    init(_ p: PersonState) {
        start = p.sleepStart; end = p.wakeTime; zone = TimeZone(identifier: p.timeZone) ?? .current
    }

    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }

    func minutes(_ date: Date) -> Int {
        let c = cal.dateComponents([.hour, .minute], from: date)
        return c.hour! * 60 + c.minute!
    }

    func contains(_ date: Date) -> Bool {
        let m = minutes(date)
        return start <= end ? (m >= start && m < end) : (m >= start || m < end)
    }

    /// Most recent wake-up moment at or before `date`.
    func lastEnd(before date: Date) -> Date {
        let today = cal.date(bySettingHour: end / 60, minute: end % 60, second: 0, of: date)!
        return today <= date ? today : cal.date(byAdding: .day, value: -1, to: today)!
    }
}

enum Store {
    // ponytail: App Group so widgets read the same state; falls back to standard if the group is missing.
    nonisolated(unsafe) static let defaults = UserDefaults(suiteName: "group.com.example.Us") ?? .standard  // UserDefaults is thread-safe

    static func load<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    static func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}

extension LoveNote {
    /// The demo partner's jar, so the jar can be tried without a second phone.
    static func demo(from p: Person) -> [LoveNote] {
        ["Open when you miss me: close your eyes, I’m holding your hand right now.",
         "I still think about the way you laughed that day.",
         "You make the distance feel small. I love you."].map { LoveNote(from: p, at: .now.addingTimeInterval(-86400), text: $0) }
    }
}

extension PersonState {
    /// Sample partner from the design, shown only before a backend is configured.
    static func demo(for person: Person) -> PersonState {
        var p = PersonState()
        p.timeZone = person == .partnerA ? "Europe/London" : "America/New_York"
        p.city = person == .partnerA ? "London" : "New York"
        p.tempC = person == .partnerA ? 8 : 22
        p.status = Status(kind: person == .partnerA ? .custom : .free, text: person == .partnerA ? "Studying" : "Free", until: nil)
        if person == .partnerB { p.sharingUntil = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: .now) }
        return p
    }
}
