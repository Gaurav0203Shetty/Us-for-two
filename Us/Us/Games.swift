import SwiftUI

// MARK: Rules (pure, unit-tested)

extension Game.Kind {
    var title: String {
        switch self {
        case .ticTacToe: "Tic-tac-toe"; case .connectFour: "Four in a row"; case .dots: "Dots and boxes"; case .memory: "Memory pairs"
        case .trivia: "Trivia"; case .wordGuess: "Word guess"; case .wouldYouRather: "Would you rather"; case .rps: "Rock paper scissors"
        }
    }
    var icon: String {
        switch self {
        case .ticTacToe: "number"; case .connectFour: "circle.grid.3x3.fill"; case .dots: "square.grid.3x3"; case .memory: "rectangle.on.rectangle"
        case .trivia: "brain"; case .wordGuess: "textformat.abc"; case .wouldYouRather: "arrow.left.arrow.right"; case .rps: "hand.raised"
        }
    }
}

enum GameRules {
    static func code(_ p: Person) -> Int { p == .partnerA ? 1 : 2 }
    static func person(_ c: Int) -> Person { c == 1 ? .partnerA : .partnerB }

    static func new(_ kind: Game.Kind, by me: Person, word: String = "") -> Game {
        switch kind {
        case .ticTacToe: Game(kind: kind, from: me, turn: me, cells: Array(repeating: 0, count: 9))
        case .connectFour: Game(kind: kind, from: me, turn: me, cells: Array(repeating: 0, count: 42))
        case .wordGuess: Game(kind: kind, from: me, turn: me.partner, cells: letters(word.isEmpty ? Words.all.randomElement()! : word))
        case .wouldYouRather: Game(kind: kind, from: me, turn: me, cells: Array(WouldYouRather.all.indices.shuffled().prefix(5)))
        case .rps: Game(kind: kind, from: me, turn: me, cells: [])
        case .dots: Game(kind: kind, from: me, turn: me, cells: Array(repeating: 0, count: 40), extra: Array(repeating: 0, count: 16))
        case .memory: Game(kind: kind, from: me, turn: me, cells: (Array(0..<8) + Array(0..<8)).shuffled(), extra: Array(repeating: 0, count: 16))
        case .trivia: Game(kind: kind, from: me, turn: me, cells: Array(Trivia.all.indices.shuffled().prefix(5)))
        }
    }

    /// Winner by most owned cells in `owned` (dots: boxes, memory: matched cards).
    private static func finish(_ g: inout Game, _ owned: [Int]) {
        guard !owned.contains(0) else { return }
        let a = owned.filter { $0 == 1 }.count, b = owned.count - a
        g.winner = a == b ? "draw" : (a > b ? Person.partnerA : .partnerB).rawValue
    }

    static let rows = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]]

    /// Tic-tac-toe: mark cell `i`; three in a row wins, a full board draws, otherwise the turn passes.
    static func ticTacToe(_ g: inout Game, _ i: Int) -> Bool {
        guard g.winner == nil, g.cells[i] == 0 else { return false }
        let me = code(g.turn)
        g.cells[i] = me
        if rows.contains(where: { $0.allSatisfy { g.cells[$0] == me } }) { g.winner = g.turn.rawValue }
        else if !g.cells.contains(0) { g.winner = "draw" }
        else { g.turn = g.turn.partner }
        return true
    }

    /// Dots and boxes, 4×4 boxes. Lines 0–19 are horizontal (row r 0…4, col c 0…3 → r*4+c),
    /// 20–39 vertical (row r 0…3, col c 0…4 → 20+r*5+c).
    static func sides(ofBox b: Int) -> [Int] {
        let r = b / 4, c = b % 4
        return [r * 4 + c, (r + 1) * 4 + c, 20 + r * 5 + c, 20 + r * 5 + c + 1]
    }

    /// Draw `line`; closing a box claims it and keeps the turn.
    static func dots(_ g: inout Game, _ line: Int) -> Bool {
        guard g.winner == nil, g.cells[line] == 0 else { return false }
        let me = code(g.turn)
        g.cells[line] = me
        var closed = false
        for b in 0..<16 where g.extra[b] == 0 && sides(ofBox: b).allSatisfy({ g.cells[$0] != 0 }) {
            g.extra[b] = me
            closed = true
        }
        if !closed { g.turn = g.turn.partner }
        finish(&g, g.extra)
        return true
    }

    /// Memory: flip card `i`. A pair is kept and you go again; a miss passes the turn
    /// (both cards stay face up until the next flip, so the other phone sees them).
    static func memory(_ g: inout Game, _ i: Int) -> Bool {
        if g.flips.count == 2 { g.flips = [] }
        guard g.winner == nil, g.extra[i] == 0, !g.flips.contains(i) else { return false }
        g.flips.append(i)
        guard g.flips.count == 2 else { return true }
        let a = g.flips[0], b = g.flips[1]
        if g.cells[a] == g.cells[b] {
            g.extra[a] = code(g.turn); g.extra[b] = code(g.turn); g.flips = []
        } else {
            g.turn = g.turn.partner
        }
        finish(&g, g.extra)
        return true
    }

    /// Four in a row: 7 columns × 6 rows, row 0 at the top, cell = row·7 + column. A piece drops to the lowest free row.
    static func connectFour(_ g: inout Game, _ col: Int) -> Bool {
        guard g.winner == nil, (0..<7).contains(col), let r = (0..<6).reversed().first(where: { g.cells[$0 * 7 + col] == 0 }) else { return false }
        let me = code(g.turn)
        g.cells[r * 7 + col] = me
        if fourInRow(g.cells, r, col, me) { g.winner = g.turn.rawValue }
        else if !g.cells.contains(0) { g.winner = "draw" }
        else { g.turn = g.turn.partner }
        return true
    }

    static func fourInRow(_ cells: [Int], _ r: Int, _ c: Int, _ v: Int) -> Bool {
        for (dr, dc) in [(0, 1), (1, 0), (1, 1), (1, -1)] {
            var n = 1
            for s in [1, -1] {
                var rr = r + dr * s, cc = c + dc * s
                while (0..<6).contains(rr) && (0..<7).contains(cc) && cells[rr * 7 + cc] == v { n += 1; rr += dr * s; cc += dc * s }
            }
            if n >= 4 { return true }
        }
        return false
    }

    /// Word guess: the starter picks a word (cells, A = 0), the other guesses letters (extra). Six balloons; each miss pops one.
    static let lives = 6
    static func letters(_ word: String) -> [Int] {
        word.uppercased().unicodeScalars.compactMap { $0.value >= 65 && $0.value <= 90 ? Int($0.value) - 65 : nil }
    }
    static func misses(_ g: Game) -> Int { g.extra.filter { !g.cells.contains($0) }.count }
    static func wordGuess(_ g: inout Game, _ letter: Int) -> Bool {
        guard g.winner == nil, (0..<26).contains(letter), !g.extra.contains(letter) else { return false }
        g.extra.append(letter)
        if Set(g.cells).isSubset(of: Set(g.extra)) { g.winner = g.from.partner.rawValue }
        else if misses(g) >= lives { g.winner = g.from.rawValue }
        return true
    }

    /// Would you rather: both pick for the same five, then see where you matched.
    static func wouldYouRather(_ g: inout Game, _ p: Person, _ picks: [Int]) {
        g.answers[p.rawValue] = picks
        if g.answers.count == 2 { g.winner = "draw" } else { g.turn = p.partner }
    }
    static func matches(_ g: Game) -> Int {
        zip(g.answers[Person.partnerA.rawValue] ?? [], g.answers[Person.partnerB.rawValue] ?? []).filter { $0 == $1 }.count
    }

    /// Rock (0) paper (1) scissors (2), first to three wins. Each round's picks stay hidden until both are in.
    static func beats(_ a: Int, _ b: Int) -> Bool { (a - b + 3) % 3 == 1 }
    static func rpsWins(_ g: Game, _ p: Person) -> Int {
        zip(g.answers[p.rawValue] ?? [], g.answers[p.partner.rawValue] ?? []).filter { beats($0, $1) }.count
    }
    static func rps(_ g: inout Game, _ p: Person, _ pick: Int) -> Bool {
        let mine = g.answers[p.rawValue] ?? [], theirs = g.answers[p.partner.rawValue] ?? []
        guard g.winner == nil, (0..<3).contains(pick), mine.count <= theirs.count else { return false }
        g.answers[p.rawValue] = mine + [pick]
        g.turn = p.partner
        for who in [p, p.partner] where rpsWins(g, who) >= 3 { g.winner = who.rawValue }
        return true
    }

    static func score(_ g: Game, _ p: Person) -> Int {
        zip(g.cells, g.answers[p.rawValue] ?? []).filter { Trivia.all[$0].answer == $1 }.count
    }

    /// Trivia: both answer the same five; the winner is decided once both have.
    static func trivia(_ g: inout Game, _ p: Person, _ picks: [Int]) {
        g.answers[p.rawValue] = picks
        guard g.answers.count == 2 else { g.turn = p.partner; return }
        let a = score(g, .partnerA), b = score(g, .partnerB)
        g.winner = a == b ? "draw" : (a > b ? Person.partnerA : .partnerB).rawValue
    }
}

enum Words {
    static let all = ["PRETZEL", "MANGO", "TRAIN", "SUNSET", "PILLOW", "BALLOON", "COFFEE", "POSTCARD", "MONSOON", "HARBOUR",
                      "PANCAKE", "LANTERN", "GALAXY", "PICNIC", "SUITCASE", "CINEMA", "BICYCLE", "BLANKET", "PASSPORT", "MOONLIGHT"]
}

enum WouldYouRather {
    static let all: [(String, String)] = [
        ("Breakfast in bed", "Dinner under the stars"), ("Live by the sea", "Live in the mountains"), ("Time-travel to the past", "Visit the future"),
        ("Always be 10 min late", "Always be 20 min early"), ("Only voice notes", "Only texts"), ("A cosy cabin weekend", "A city weekend"),
        ("Read each other’s minds", "Feel each other’s feelings"), ("Never use a phone again", "Never watch a film again"),
        ("Sweet forever", "Savoury forever"), ("Teleport anywhere", "Pause time"), ("Dance badly in public", "Sing badly in public"),
        ("Road trip", "Train across a country"), ("Sunrise hike", "Midnight swim"), ("A pet dog", "A pet cat"),
        ("Know every language", "Play every instrument"), ("Live without music", "Live without films"),
        ("Rain all day indoors", "Sun all day outdoors"), ("Fancy restaurant", "Street food crawl"), ("Big wedding", "Tiny wedding"),
        ("Write a love letter", "Get a love letter"), ("Plan every trip", "Be surprised every trip"), ("Snow day", "Beach day"),
        ("Be famous", "Be rich and anonymous"), ("Movie night in", "Concert night out"), ("Cook together", "Order in together"),
        ("Have a rewind button", "Have a pause button"), ("Speak to animals", "Fly"), ("Long call", "Long letter"),
        ("Matching tattoos", "Matching rings"), ("Spend a day as me", "Have me spend a day as you"),
        ("Visit every country", "Live in one place you love"), ("Morning person", "Night owl"), ("Cuddle", "Space while sleeping"),
        ("Surprise visit", "Planned visit you can count down to"), ("Picnic", "Rooftop bar"), ("Forget birthdays", "Forget anniversaries"),
    ]
}

enum Trivia {
    struct Q { let q: String; let options: [String]; let answer: Int }
    static let all: [Q] = [
        Q(q: "Which planet is known as the Red Planet?", options: ["Venus", "Mars", "Jupiter", "Mercury"], answer: 1),
        Q(q: "How many minutes are in a day?", options: ["1,440", "1,240", "2,400", "1,000"], answer: 0),
        Q(q: "What is the capital of Australia?", options: ["Sydney", "Melbourne", "Canberra", "Perth"], answer: 2),
        Q(q: "Which ocean is the largest?", options: ["Atlantic", "Indian", "Arctic", "Pacific"], answer: 3),
        Q(q: "Who painted the Mona Lisa?", options: ["Van Gogh", "Da Vinci", "Picasso", "Monet"], answer: 1),
        Q(q: "What’s the chemical symbol for gold?", options: ["Go", "Gd", "Au", "Ag"], answer: 2),
        Q(q: "How many legs does a spider have?", options: ["6", "8", "10", "12"], answer: 1),
        Q(q: "Which is the longest river in the world?", options: ["Amazon", "Nile", "Yangtze", "Danube"], answer: 1),
        Q(q: "What is the hardest natural substance?", options: ["Gold", "Iron", "Diamond", "Quartz"], answer: 2),
        Q(q: "Which language has the most native speakers?", options: ["English", "Hindi", "Spanish", "Mandarin"], answer: 3),
        Q(q: "How many hearts does an octopus have?", options: ["1", "2", "3", "4"], answer: 2),
        Q(q: "Which instrument has 88 keys?", options: ["Organ", "Piano", "Accordion", "Harpsichord"], answer: 1),
        Q(q: "What is the smallest prime number?", options: ["0", "1", "2", "3"], answer: 2),
        Q(q: "Which city is home to the Taj Mahal?", options: ["Delhi", "Jaipur", "Agra", "Mumbai"], answer: 2),
        Q(q: "What do bees make?", options: ["Wax only", "Honey", "Silk", "Milk"], answer: 1),
        Q(q: "Which gas do plants take in?", options: ["Oxygen", "Nitrogen", "Carbon dioxide", "Helium"], answer: 2),
        Q(q: "How many players does a football (soccer) team have on the pitch?", options: ["9", "10", "11", "12"], answer: 2),
        Q(q: "Which is the closest star to Earth?", options: ["Sirius", "The Sun", "Polaris", "Alpha Centauri"], answer: 1),
        Q(q: "What’s the tallest animal?", options: ["Elephant", "Giraffe", "Moose", "Camel"], answer: 1),
        Q(q: "Which festival is called the Festival of Lights?", options: ["Holi", "Diwali", "Eid", "Pongal"], answer: 1),
        Q(q: "How many continents are there?", options: ["5", "6", "7", "8"], answer: 2),
        Q(q: "Which fruit has its seeds on the outside?", options: ["Kiwi", "Strawberry", "Fig", "Banana"], answer: 1),
        Q(q: "What does a thermometer measure?", options: ["Pressure", "Temperature", "Humidity", "Speed"], answer: 1),
        Q(q: "Which metal is liquid at room temperature?", options: ["Lead", "Mercury", "Tin", "Zinc"], answer: 1),
        Q(q: "Who wrote ‘Romeo and Juliet’?", options: ["Dickens", "Shakespeare", "Austen", "Goethe"], answer: 1),
        Q(q: "What colour do you get mixing blue and yellow?", options: ["Purple", "Orange", "Green", "Brown"], answer: 2),
    ]
}

// MARK: Screens

struct GamesScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var opened: UUID?
    @State private var askWord = false

    var body: some View {
        List {
            Section("Play") {
                ForEach(Game.Kind.allCases) { k in
                    Button { open(k) } label: {
                        HStack {
                            Label(k.title, systemImage: k.icon)
                            Spacer()
                            if let g = ongoing(k) {
                                Text(GameScreen.status(g, model) == "Your turn" ? "Your turn" : "Continue")
                                    .font(.footnote.weight(.semibold)).foregroundColor(.usTint)
                            } else {
                                Text("New").font(.footnote).foregroundColor(.usInk2)
                            }
                        }
                    }
                }
            }
            Section("Your games") {
                if model.games.isEmpty { Text("Start one above. You take turns whenever you like.").foregroundColor(.usInk2) }
                ForEach(sorted) { g in
                    NavigationLink { GameScreen(id: g.id) } label: {
                        HStack {
                            Label(g.kind.title, systemImage: g.kind.icon)
                            Spacer()
                            let status = GameScreen.status(g, model)
                            Text(status).font(.footnote.weight(status == "Your turn" ? .semibold : .regular))
                                .foregroundColor(status == "Your turn" ? .usTint : .usInk2)
                        }
                    }
                    .swipeActions {
                        if g.from == model.who {
                            Button(role: .destructive) {
                                model.games.removeAll { $0.id == g.id }
                                (Sync.shared.backend as? FirebaseSync)?.remove("games", id: g.id)
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
            }
        }
        .tint(.usTint)
        .navigationTitle("Games")
        .navigationDestination(isPresented: Binding(get: { opened != nil }, set: { if !$0 { opened = nil } })) {
            if let opened { GameScreen(id: opened) }
        }
        .wordPrompt(isPresented: $askWord) { start(.wordGuess, word: $0) }
    }

    /// Games waiting on me first, then ongoing, then finished; newest first within each.
    private var sorted: [Game] {
        func rank(_ g: Game) -> Int { g.winner != nil ? 2 : GameScreen.status(g, model) == "Your turn" ? 0 : 1 }
        return model.games.sorted { (rank($0), $1.at) < (rank($1), $0.at) }
    }

    private func ongoing(_ k: Game.Kind) -> Game? { model.games.filter { $0.kind == k && $0.winner == nil }.max { $0.at < $1.at } }

    /// One game of each kind at a time: tapping it again continues that game instead of piling up new ones.
    private func open(_ k: Game.Kind) {
        if let g = ongoing(k) { opened = g.id } else if k == .wordGuess { askWord = true } else { start(k) }
    }

    private func start(_ k: Game.Kind, word: String = "") {
        let g = GameRules.new(k, by: model.who, word: word)
        model.games.append(g)
        (Sync.shared.backend as? FirebaseSync)?.save("games", g, id: g.id, new: true)
        Sync.shared.send(.game("started \(k.title). Your move 🎲"))
        opened = g.id
    }
}

struct GameScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var id: UUID          // changes on Rematch, so the new game opens right here
    @State private var picks: [Int] = []
    @State private var askWord = false

    init(id: UUID) { _id = State(initialValue: id) }

    private var game: Game? { model.games.first { $0.id == id } }
    /// Simulator/demo has no second phone, so both turns are played here.
    private var myTurn: Bool {
        guard let g = game, g.winner == nil else { return false }
        if !Sync.isConfigured { return true }
        return g.kind == .wordGuess ? g.from != model.who : g.turn == model.who
    }

    static func status(_ g: Game, _ m: AppModel) -> String {
        let partner = m.who.partner
        if g.kind == .wouldYouRather, g.winner != nil { return "Matched \(GameRules.matches(g)) of \(g.cells.count)\(GameRules.matches(g) == g.cells.count ? " 💞" : "")" }
        if let w = g.winner { return w == "draw" ? "Draw" : w == m.who.rawValue ? "You won 🎉" : "\(partner.name) won" }
        switch g.kind {
        case .trivia, .wouldYouRather: return g.answers[m.who.rawValue] == nil ? "Your turn" : "Waiting for \(partner.name)"
        case .rps:
            return (g.answers[m.who.rawValue] ?? []).count <= (g.answers[partner.rawValue] ?? []).count ? "Your turn" : "Waiting for \(partner.name)"
        case .wordGuess: return g.from == m.who ? "\(partner.name) is guessing" : "Your turn"
        default: return g.turn == m.who ? "Your turn" : "\(partner.name)’s turn"
        }
    }

    var body: some View {
        ScrollView {
            if let g = game {
                VStack(spacing: 24) {
                    Text(Self.status(g, model)).font(.title2.weight(.semibold))
                    switch g.kind {
                    case .ticTacToe:
                        let mine = GameRules.code(model.who) == 1 ? "✕" : "◯", theirs = mine == "✕" ? "◯" : "✕"
                        Text("You \(mine) · \(model.who.partner.name) \(theirs)").font(.subheadline).foregroundColor(.usInk2)
                        ticTacToe(g)
                    case .connectFour: connectFour(g)
                    case .wordGuess: wordGuess(g)
                    case .wouldYouRather: wouldYouRather(g)
                    case .rps: rps(g)
                    case .dots: dots(g)
                    case .memory: memory(g)
                    case .trivia: trivia(g)
                    }
                    if g.kind == .dots || g.kind == .memory { scoreLine(g) }
                    if g.winner != nil { PrimaryButton(g.kind == .wouldYouRather ? "Five more" : "Rematch") { rematch(g.kind) } }
                    // After "Five more" / a rematch, the finished one (with both answers) is one tap away.
                    if g.winner == nil, let last = model.games.filter({ $0.kind == g.kind && $0.winner != nil }).max(by: { $0.at < $1.at }) {
                        NavigationLink { GameScreen(id: last.id) } label: {
                            HStack {
                                Text("Last game").font(.headline)
                                Spacer()
                                Text(Self.status(last, model)).font(.subheadline).foregroundColor(.usInk2)
                                Image(systemName: "chevron.right").foregroundColor(.usInk2)
                            }
                            .padding(16).background(Color.usSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(24)
            }
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle(game?.kind.title ?? "Game").navigationBarTitleDisplayMode(.inline)
        .wordPrompt(isPresented: $askWord) { w in startRematch(.wordGuess, word: w) }
    }

    // MARK: Boards

    private func ticTacToe(_ g: Game) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(92), spacing: 8), count: 3), spacing: 8) {
            ForEach(0..<9, id: \.self) { i in
                Button { move(g) { GameRules.ticTacToe(&$0, i) } } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.usSurface)
                        if g.cells[i] != 0 {
                            Image(systemName: g.cells[i] == 1 ? "xmark" : "circle").font(.system(size: 40, weight: .bold))
                                .foregroundColor(GameRules.person(g.cells[i]).ink)
                        }
                    }
                    .frame(width: 92, height: 92)
                }
                .accessibilityLabel("Cell \(i + 1)")
                .disabled(!myTurn || g.cells[i] != 0)
            }
        }
    }

    private func dots(_ g: Game) -> some View {
        let s: CGFloat = 64, pad: CGFloat = 16
        return ZStack(alignment: .topLeading) {
            ForEach(0..<16, id: \.self) { b in
                RoundedRectangle(cornerRadius: 6)
                    .fill(g.extra[b] == 0 ? Color.clear : GameRules.person(g.extra[b]).soft)
                    .frame(width: s - 10, height: s - 10)
                    .position(x: pad + (CGFloat(b % 4) + 0.5) * s, y: pad + (CGFloat(b / 4) + 0.5) * s)
            }
            ForEach(0..<40, id: \.self) { l in
                let horizontal = l < 20
                let r = horizontal ? l / 4 : (l - 20) / 5, c = horizontal ? l % 4 : (l - 20) % 5
                Button { move(g) { GameRules.dots(&$0, l) } } label: {
                    Capsule().fill(g.cells[l] == 0 ? Color.usInk3.opacity(0.35) : GameRules.person(g.cells[l]).ink)
                        .frame(width: horizontal ? s - 14 : 8, height: horizontal ? 8 : s - 14)
                        .frame(width: horizontal ? s - 14 : 36, height: horizontal ? 36 : s - 14)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Line \(l + 1)")
                .disabled(!myTurn || g.cells[l] != 0)
                .position(x: pad + (horizontal ? (CGFloat(c) + 0.5) * s : CGFloat(c) * s),
                          y: pad + (horizontal ? CGFloat(r) * s : (CGFloat(r) + 0.5) * s))
            }
            ForEach(0..<25, id: \.self) { d in
                Circle().fill(Color.usInk).frame(width: 9, height: 9)
                    .position(x: pad + CGFloat(d % 5) * s, y: pad + CGFloat(d / 5) * s)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: pad * 2 + 4 * s, height: pad * 2 + 4 * s)
    }

    private func connectFour(_ g: Game) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { c in
                Button { move(g) { GameRules.connectFour(&$0, c) } } label: {
                    VStack(spacing: 6) {
                        ForEach(0..<6, id: \.self) { r in
                            let v = g.cells[r * 7 + c]
                            Circle().fill(v == 0 ? Color.usBg : GameRules.person(v).color).frame(width: 38, height: 38)
                                .overlay(Circle().stroke(Color.usSep))
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Column \(c + 1)")
                .disabled(!myTurn || g.cells[c] != 0)
            }
        }
        .padding(10)
        .background(Color.usSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder private func wordGuess(_ g: Game) -> some View {
        let misses = GameRules.misses(g)
        let setter = g.from == model.who && Sync.isConfigured
        Text(String(repeating: "🎈", count: GameRules.lives - misses) + String(repeating: "💥", count: misses)).font(.system(size: 30))
            .accessibilityLabel("\(GameRules.lives - misses) balloons left")
        Text(g.cells.map { g.extra.contains($0) || g.winner != nil ? String(UnicodeScalar(UInt8($0 + 65))) : "_" }.joined(separator: " "))
            .font(.system(size: 34, weight: .bold, design: .monospaced)).minimumScaleFactor(0.5).lineLimit(1)
            .accessibilityLabel("Word: \(g.cells.map { g.extra.contains($0) || g.winner != nil ? String(UnicodeScalar(UInt8($0 + 65))) : "blank" }.joined(separator: " "))")
        if setter {
            Text("Your word. \(model.who.partner.name) guesses a letter at a time.").font(.subheadline).foregroundColor(.usInk2)
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
            ForEach(0..<26, id: \.self) { l in
                let used = g.extra.contains(l), hit = g.cells.contains(l)
                Button { move(g) { GameRules.wordGuess(&$0, l) } } label: {
                    Text(String(UnicodeScalar(UInt8(l + 65)))).font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .foregroundColor(used ? (hit ? .usOnTint : .usInk3) : .usInk)
                        .background(used ? (hit ? Color.usLive : Color.usFill) : Color.usSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Letter \(String(UnicodeScalar(UInt8(l + 65))))")
                .disabled(!myTurn || used || setter)
            }
        }
    }

    @ViewBuilder private func wouldYouRather(_ g: Game) -> some View {
        let me = model.who, partner = me.partner
        let answering = g.answers[me.rawValue] == nil ? me : (!Sync.isConfigured && g.answers[partner.rawValue] == nil ? partner : nil)
        if let answering, g.winner == nil, picks.count < g.cells.count {
            let q = WouldYouRather.all[g.cells[picks.count]]
            VStack(spacing: 14) {
                Text("\(picks.count + 1) of \(g.cells.count)\(answering == me ? "" : " · as \(partner.name)")").font(.footnote).foregroundColor(.usInk2)
                Text("Would you rather…").font(.feeling)
                ForEach([q.0, q.1].indices, id: \.self) { o in
                    Button { pickWYR(g, o, as: answering) } label: {
                        Text(o == 0 ? q.0 : q.1).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 86).padding(.horizontal, 12)
                            .background((o == 0 ? me : partner).soft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("option\(o)")
                    if o == 0 { Text("or").foregroundColor(.usInk2) }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if g.winner == nil { Text("Waiting for \(partner.name) to choose").font(.headline) }
                ForEach(g.cells.indices, id: \.self) { i in
                    let q = WouldYouRather.all[g.cells[i]], a = g.answers[me.rawValue]?[i], b = g.answers[partner.rawValue]?[i]
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(q.0) or \(q.1)?").font(.subheadline.weight(.semibold))
                        if let a { Text("You: \(a == 0 ? q.0 : q.1)").font(.caption).foregroundColor(me.ink) }
                        if let b, g.winner != nil { Text("\(partner.name): \(b == 0 ? q.0 : q.1)\(a == b ? " ✓" : "")").font(.caption).foregroundColor(partner.ink) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private static let hands = ["✊", "✋", "✌️"], handNames = ["Rock", "Paper", "Scissors"]

    @ViewBuilder private func rps(_ g: Game) -> some View {
        let me = model.who, partner = me.partner
        let mine = g.answers[me.rawValue] ?? [], theirs = g.answers[partner.rawValue] ?? []
        Text("You \(GameRules.rpsWins(g, me)) · \(partner.name) \(GameRules.rpsWins(g, partner)) · first to 3").font(.subheadline).foregroundColor(.usInk2)
        if g.winner == nil {
            if mine.count <= theirs.count || !Sync.isConfigured {
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { h in
                        Button { playRPS(g, h) } label: {
                            Text(Self.hands[h]).font(.system(size: 46)).frame(width: 92, height: 92)
                                .background(Color.usSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Self.handNames[h])
                    }
                }
            } else {
                Text("You picked \(Self.hands[mine.last!]). Waiting for \(partner.name)…").font(.headline)
            }
        }
        VStack(spacing: 8) {
            ForEach(Array(zip(mine, theirs).enumerated()).reversed(), id: \.offset) { i, pair in
                HStack {
                    Text("Round \(i + 1)").font(.footnote).foregroundColor(.usInk2)
                    Spacer()
                    Text("\(Self.hands[pair.0]) vs \(Self.hands[pair.1])").font(.title3)
                    Spacer()
                    Text(GameRules.beats(pair.0, pair.1) ? "You" : GameRules.beats(pair.1, pair.0) ? partner.name : "Tie")
                        .font(.footnote.weight(.semibold)).foregroundColor(GameRules.beats(pair.0, pair.1) ? me.ink : GameRules.beats(pair.1, pair.0) ? partner.ink : .usInk2)
                }
            }
        }
    }

    private static let faces = ["🍓", "🌙", "🚋", "🐱", "🌻", "🍕", "🎧", "💌"]

    private func memory(_ g: Game) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(70), spacing: 8), count: 4), spacing: 8) {
            ForEach(0..<16, id: \.self) { i in
                let up = g.extra[i] != 0 || g.flips.contains(i)
                Button { move(g) { GameRules.memory(&$0, i) } } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(g.extra[i] != 0 ? GameRules.person(g.extra[i]).soft : up ? Color.usSurface : Color.usTint.opacity(0.25))
                        Text(up ? Self.faces[g.cells[i]] : "?").font(.system(size: up ? 32 : 22, weight: .bold))
                    }
                    .frame(width: 70, height: 88)
                }
                .accessibilityLabel(up ? Self.faces[g.cells[i]] : "Card \(i + 1)")
                .disabled(!myTurn || g.extra[i] != 0)
            }
        }
    }

    @ViewBuilder private func trivia(_ g: Game) -> some View {
        let me = model.who, partner = me.partner
        // Demo/simulator: once my answers are in, the next round is played as the other person.
        let answering = g.answers[me.rawValue] == nil ? me : (!Sync.isConfigured && g.answers[partner.rawValue] == nil ? partner : nil)
        if let answering, picks.count < g.cells.count {
            let q = Trivia.all[g.cells[picks.count]]
            VStack(alignment: .leading, spacing: 12) {
                Text("\(picks.count + 1) of \(g.cells.count)\(answering == me ? "" : " · as \(partner.name)")").font(.footnote).foregroundColor(.usInk2)
                Text(q.q).font(.feeling)
                ForEach(q.options.indices, id: \.self) { o in
                    ChoiceRow(title: q.options[o], detail: "", selected: false) { pick(g, o, as: answering) }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                Text("You \(GameRules.score(g, me))/\(g.cells.count)" + (g.answers[partner.rawValue] == nil ? " · waiting for \(partner.name)" : " · \(partner.name) \(GameRules.score(g, partner))/\(g.cells.count)"))
                    .font(.headline)
                ForEach(g.cells.indices, id: \.self) { i in
                    let q = Trivia.all[g.cells[i]]
                    VStack(alignment: .leading, spacing: 4) {
                        Text(q.q).font(.subheadline.weight(.semibold))
                        Text("Answer: \(q.options[q.answer])").font(.subheadline).foregroundColor(.green)
                        if let mine = g.answers[me.rawValue]?[i] { Text("You: \(q.options[mine])").font(.caption).foregroundColor(me.ink) }
                        if let theirs = g.answers[partner.rawValue]?[i] { Text("\(partner.name): \(q.options[theirs])").font(.caption).foregroundColor(partner.ink) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func scoreLine(_ g: Game) -> some View {
        let unit = g.kind == .memory ? 2 : 1
        let mine = g.extra.filter { $0 == GameRules.code(model.who) }.count / unit
        let theirs = g.extra.filter { $0 == GameRules.code(model.who.partner) }.count / unit
        return Text("You \(mine) · \(model.who.partner.name) \(theirs)").font(.subheadline).foregroundColor(.usInk2)
    }

    // MARK: Moves

    private func move(_ g: Game, _ rule: (inout Game) -> Bool) {
        var next = g
        guard myTurn, rule(&next) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        save(next, before: g)
        // Memory miss: both cards stay up long enough to see (on both phones), then turn back over.
        if next.kind == .memory, next.flips.count == 2 {
            let shown = next.flips
            Task {
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                guard let now = model.games.first(where: { $0.id == next.id }), now.flips == shown else { return }
                var closed = now
                closed.flips = []
                save(closed, before: now)
            }
        }
    }

    private func pickWYR(_ g: Game, _ o: Int, as who: Person) {
        picks.append(o)
        guard picks.count == g.cells.count else { return }
        var next = g
        GameRules.wouldYouRather(&next, who, picks)
        picks = []
        save(next, before: g)
    }

    /// Demo/simulator: the other side picks at random straight after.
    private func playRPS(_ g: Game, _ h: Int) {
        var next = g
        let me = model.who
        let who = !Sync.isConfigured && (g.answers[me.rawValue] ?? []).count > (g.answers[me.partner.rawValue] ?? []).count ? me.partner : me
        guard GameRules.rps(&next, who, h) else { return }
        if !Sync.isConfigured, who == me, next.winner == nil { _ = GameRules.rps(&next, me.partner, .random(in: 0..<3)) }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        save(next, before: g)
    }

    private func pick(_ g: Game, _ o: Int, as who: Person) {
        picks.append(o)
        guard picks.count == g.cells.count else { return }
        var next = g
        GameRules.trivia(&next, who, picks)
        picks = []
        save(next, before: g)
    }

    private func save(_ g: Game, before: Game) {
        guard let i = model.games.firstIndex(where: { $0.id == g.id }) else { return }
        model.games[i] = g
        (Sync.shared.backend as? FirebaseSync)?.save("games", g, id: g.id, new: false)
        if g.winner != nil, before.winner == nil {
            Sync.shared.send(.game("finished \(g.kind.title): \(g.winner == "draw" ? "it’s a draw" : g.winner == model.who.rawValue ? "they won 🏆" : "you won 🏆")"))
        } else if g.turn != before.turn, g.turn == model.who.partner || (g.kind == .wordGuess && g.extra.count > before.extra.count && g.extra.count % 5 == 0) {
            Sync.shared.send(.game("played \(g.kind.title). Your turn 🎲"))
        }
    }

    private func rematch(_ k: Game.Kind) {
        if k == .wordGuess { askWord = true } else { startRematch(k) }
    }

    private func startRematch(_ k: Game.Kind, word: String = "") {
        // From an old game: one's already going, so carry on with that rather than piling up another.
        if let going = model.games.filter({ $0.kind == k && $0.winner == nil }).max(by: { $0.at < $1.at }) { picks = []; id = going.id; return }
        let g = GameRules.new(k, by: model.who, word: word)
        model.games.append(g)
        (Sync.shared.backend as? FirebaseSync)?.save("games", g, id: g.id, new: true)
        Sync.shared.send(.game("wants a rematch: \(k.title) 🎲"))
        picks = []
        id = g.id
    }
}

extension View {
    /// Word guess: the starter types a secret word (or lets the app pick one).
    func wordPrompt(isPresented: Binding<Bool>, start: @escaping (String) -> Void) -> some View {
        modifier(WordPrompt(shown: isPresented, start: start))
    }
}

private struct WordPrompt: ViewModifier {
    @Binding var shown: Bool
    let start: (String) -> Void
    @State private var word = ""
    func body(content: Content) -> some View {
        content.alert("A word for them to guess", isPresented: $shown) {
            TextField("Secret word", text: $word).textInputAutocapitalization(.characters).autocorrectionDisabled()
            Button("Start") { let w = word; word = ""; start(GameRules.letters(w).count >= 3 ? w : "") }
            Button("Surprise word") { word = ""; start("") }
            Button("Cancel", role: .cancel) { word = "" }
        } message: { Text("Letters only, at least 3. They get six balloons; every wrong letter pops one.") }
    }
}

extension AppModel {
    /// Games waiting on me, for the red badges.
    var gamesMyTurn: Int { games.filter { GameScreen.status($0, self) == "Your turn" }.count }
}
