import SwiftUI

@MainActor private var fb: FirebaseSync? { Sync.shared.backend as? FirebaseSync }

// MARK: Date ideas for long distance

enum DateIdeas {
    struct Idea: Identifiable { let kind: String; let emoji: String; let title: String; let how: String; var id: String { title } }
    static let kinds = ["Cosy", "Food", "Creative", "Play", "Out & about", "Deep", "Surprise"]
    static let all: [Idea] = [
        Idea(kind: "Cosy", emoji: "🍿", title: "Watch party", how: "Start the same film at the same moment with a 3-2-1 on a call."),
        Idea(kind: "Cosy", emoji: "📚", title: "Read to each other", how: "Pick a short story and take turns reading pages aloud."),
        Idea(kind: "Cosy", emoji: "🛁", title: "Pamper night", how: "Face masks, candles and a long call in your cosiest clothes."),
        Idea(kind: "Cosy", emoji: "🌙", title: "Fall asleep on a call", how: "Keep the call on while you both drift off."),
        Idea(kind: "Cosy", emoji: "🧸", title: "Pyjama breakfast", how: "Wake up together on video and eat breakfast in bed."),
        Idea(kind: "Cosy", emoji: "🎧", title: "Listening party", how: "Take turns playing songs that remind you of each other."),
        Idea(kind: "Food", emoji: "🍝", title: "Cook the same recipe", how: "Pick a dish, shop separately, cook it together on video."),
        Idea(kind: "Food", emoji: "🛵", title: "Order for each other", how: "Each of you sends a surprise delivery to the other’s door."),
        Idea(kind: "Food", emoji: "🍫", title: "Snack taste test", how: "Buy the same five snacks and rate them together."),
        Idea(kind: "Food", emoji: "☕️", title: "Coffee date", how: "Same time, same drink, thirty minutes, nothing else on."),
        Idea(kind: "Food", emoji: "🧁", title: "Bake-off", how: "Same recipe, compare results, judge each other harshly."),
        Idea(kind: "Food", emoji: "🍹", title: "Mocktail night", how: "Invent a drink each and talk the other through making it."),
        Idea(kind: "Creative", emoji: "🎨", title: "Draw each other", how: "Twenty minutes drawing each other on video, then the big reveal."),
        Idea(kind: "Creative", emoji: "✍️", title: "Write a story together", how: "Alternate sentences in chat until it ends somewhere silly."),
        Idea(kind: "Creative", emoji: "📸", title: "Photo challenge", how: "Five photos each on a theme (red, round, ‘us’), share at the end."),
        Idea(kind: "Creative", emoji: "🎤", title: "Karaoke night", how: "Sing duets over a lyrics video. No skipping the high notes."),
        Idea(kind: "Creative", emoji: "🪴", title: "Grow the same plant", how: "Plant the same seeds and send each other updates."),
        Idea(kind: "Creative", emoji: "💌", title: "Letter night", how: "Write paper letters at the same time and post them the next day."),
        Idea(kind: "Play", emoji: "🎮", title: "Game night", how: "Play a co-op game together, or every game in Us."),
        Idea(kind: "Play", emoji: "🧩", title: "Race a puzzle", how: "Same online jigsaw at the same time. Loser plans the next date."),
        Idea(kind: "Play", emoji: "🃏", title: "The 36 questions", how: "Go through the famous 36 questions for falling in love."),
        Idea(kind: "Play", emoji: "🕵️", title: "Mystery night", how: "Solve an online escape room or murder mystery together."),
        Idea(kind: "Play", emoji: "🧠", title: "How well do you know me", how: "Twenty questions each about the other. Keep score."),
        Idea(kind: "Play", emoji: "🐾", title: "Pet spa day", how: "Feed, bathe, dress up and play with your pet together in Us."),
        Idea(kind: "Out & about", emoji: "🚶", title: "Walk together", how: "Go for a walk at the same time and show each other your streets."),
        Idea(kind: "Out & about", emoji: "🌅", title: "Sunrise, sunset", how: "One of you watches the sunrise while the other watches the sunset."),
        Idea(kind: "Out & about", emoji: "🛒", title: "Grocery date", how: "Video call round the supermarket and pick snacks for each other."),
        Idea(kind: "Out & about", emoji: "🏛", title: "Virtual museum", how: "Take a museum tour online together (Google Arts & Culture)."),
        Idea(kind: "Out & about", emoji: "🗺", title: "Plan the dream trip", how: "Build a day-by-day plan for a trip you’ll take together."),
        Idea(kind: "Out & about", emoji: "🏠", title: "House hunting", how: "Browse homes you’d love to live in one day, and argue about kitchens."),
        Idea(kind: "Deep", emoji: "🫶", title: "Gratitude round", how: "Each say ten things you’re grateful for about the other."),
        Idea(kind: "Deep", emoji: "🔮", title: "Future night", how: "Talk through where you’ll be in one, five and ten years."),
        Idea(kind: "Deep", emoji: "📼", title: "Memory lane", how: "Go through old photos and tell the story behind each one."),
        Idea(kind: "Deep", emoji: "💭", title: "Love languages chat", how: "Both do the Love languages quiz, then talk about what surprised you."),
        Idea(kind: "Deep", emoji: "🧭", title: "Values talk", how: "What matters most to each of you, and why?"),
        Idea(kind: "Deep", emoji: "📦", title: "Plan a care package", how: "Make a list of little things to send each other this month."),
        Idea(kind: "Surprise", emoji: "🎁", title: "Mystery box", how: "Post a box of five little things to open together on a call."),
        Idea(kind: "Surprise", emoji: "🌷", title: "Flowers at the door", how: "Send flowers or a plant to their door, no warning."),
        Idea(kind: "Surprise", emoji: "🎵", title: "Make a playlist", how: "Make each other a playlist and listen to it together."),
        Idea(kind: "Surprise", emoji: "📹", title: "Week in a minute", how: "Make a one-minute video of your week and watch them together."),
        Idea(kind: "Surprise", emoji: "🍰", title: "Dessert drop", how: "Get a dessert delivered at an agreed time and eat it together."),
        Idea(kind: "Surprise", emoji: "🎟", title: "Book the next visit", how: "Book the tickets together on a call. The best date of all."),
    ]
}

struct DateIdeasScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var picked: DateIdeas.Idea?
    @State private var planning: DateIdeas.Idea?
    @State private var kind = "All"
    @State private var noFaceTime = false

    var body: some View {
        let done = Set(model.datesDone.map(\.idea))
        List {
            Section {
                if let i = picked {
                    card(i, done.contains(i.title))
                        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in   // swipe the card away for another
                            if abs(v.translation.width) > abs(v.translation.height) * 2 { roll(done) }
                        })
                        .accessibilityAction(named: "Another idea") { roll(done) }
                }
                Button { roll(done) } label: {
                    Label(picked == nil ? "Pick one for us" : "Pick another", systemImage: "dice").font(.headline)
                }
                .accessibilityLabel("Pick one for us")
            } footer: {
                Text(done.isEmpty ? "\(DateIdeas.all.count) ideas made for being apart." : "You’ve done \(done.count) of \(DateIdeas.all.count) together 💕")
            }
            Section {
                Picker("Kind", selection: $kind) {
                    Text("All").tag("All")
                    ForEach(DateIdeas.kinds, id: \.self) { Text($0).tag($0) }
                }
            }
            ForEach(DateIdeas.kinds.filter { kind == "All" || $0 == kind }, id: \.self) { k in
                Section(k) {
                    ForEach(DateIdeas.all.filter { $0.kind == k }) { i in
                        Button { withAnimation { picked = i } } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Text(i.emoji).font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(i.title).font(.body.weight(.semibold)).foregroundColor(.usInk)
                                    Text(i.how).font(.subheadline).foregroundColor(.usInk2)
                                }
                                Spacer()
                                if done.contains(i.title) { Image(systemName: "checkmark.circle.fill").foregroundColor(.usLive) }
                            }
                        }
                        .accessibilityLabel(i.title)
                    }
                }
            }
        }
        .tint(.usTint)
        .navigationTitle("Date ideas")
        .sheet(item: $planning) { i in
            CallTimeSheet(title: "Plan this date", subject: "\(i.emoji) \(i.title)") { when in plan(i, at: when) }
        }
        .alert("Can’t call yet", isPresented: $noFaceTime) { Button("OK", role: .cancel) {} } message: { Text(model.noFaceTimeText) }
    }

    private func card(_ i: DateIdeas.Idea, _ isDone: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text(i.emoji).font(.system(size: 44)); Spacer(); if isDone { Label("Done", systemImage: "checkmark.circle.fill").foregroundColor(.usLive) } }
            Text(i.title).font(.title2.weight(.bold)).accessibilityIdentifier("ideaTitle")
            Text(i.how).foregroundColor(.usInk2)
            FlowLayout(spacing: 8) {   // wraps on small phones instead of squashing
                Button { suggest(i) } label: { Text("Suggest in chat").chip() }.buttonStyle(.plain)
                Button { planning = i } label: { Text("Plan a time").chip() }.buttonStyle(.plain)
                if !isDone { Button { markDone(i) } label: { Text("We did it ✓").chip() }.buttonStyle(.plain) }
            }
        }
        .padding(.vertical, 8)
    }

    private func roll(_ done: Set<String>) {
        let fresh = DateIdeas.all.filter { !done.contains($0.title) && $0.title != picked?.title }
        withAnimation(.spring(response: 0.35)) { picked = (fresh.isEmpty ? DateIdeas.all : fresh).randomElement() }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func suggest(_ i: DateIdeas.Idea) {
        model.sendMessage(Message(from: model.who, kind: .text, text: "💡 Date idea: \(i.emoji) \(i.title). \(i.how) Up for it?"))
        model.show("Sent to chat")
    }

    private func plan(_ i: DateIdeas.Idea, at when: Date?) {
        guard let when else { if !model.callPartner() { noFaceTime = true }; return }
        model.requestCall(Event(owner: model.who, title: "💕 \(i.title)", start: when, end: when.addingTimeInterval(3600), kind: .call, shared: true, request: true))
        model.sendMessage(Message(from: model.who, kind: .text, text: "💕 Date: \(i.emoji) \(i.title) · \(when.formatted(.dateTime.weekday().hour().minute()))"))
    }

    private func markDone(_ i: DateIdeas.Idea) {
        let d = DateDone(from: model.who, idea: i.title)
        model.datesDone.append(d)
        fb?.save("dates", d, id: d.id, new: true)
        Sync.shared.send(.other("date", "\(i.emoji) \(i.title)"))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: Love languages and needs

enum LoveLanguage {
    static let names = ["Words of affirmation", "Quality time", "Thoughtful gifts", "Acts of service", "Physical touch"]
    static let emoji = ["💬", "⏳", "🎁", "🛠", "🤲"]
    /// Each pair weighs two languages against each other; every language appears six times.
    static let questions: [((String, Int), (String, Int))] = [
        (("You send me a long message about what you love about me", 0), ("You plan an hour-long call just for us", 1)),
        (("A surprise parcel arrives with something you picked for me", 2), ("You sort out something annoying for me, like a booking", 3)),
        (("We fall asleep on a call together", 4), ("You tell me you’re proud of me", 0)),
        (("Your full attention on a call, notifications off", 1), ("You send a little gift just because", 2)),
        (("You help me plan my week when it’s chaos", 3), ("We hold the Hold circle together until we both feel it", 4)),
        (("A voice note out of nowhere saying you miss me", 0), ("You remember the little thing I mentioned and get it for me", 2)),
        (("We do something at the same time, like a film", 1), ("You order me food when I’m too tired to cook", 3)),
        (("You bring me something from your city when you visit", 2), ("A long hug the moment we meet", 4)),
        (("You help me fix a problem, not just listen", 3), ("You compliment me out of the blue", 0)),
        (("Holding hands all day when we’re together", 4), ("A whole day with no plans, just us", 1)),
        (("Love notes I can read again later", 0), ("You take care of planning our next visit", 3)),
        (("A daily call, even a short one", 1), ("Sitting close, your head on my shoulder", 4)),
        (("A playlist you made just for me", 2), ("You say ‘I love you’ first, often", 0)),
        (("You do the boring parts of a trip so I can enjoy it", 3), ("A walk together on video, showing me your street", 1)),
        (("A kiss on the forehead", 4), ("Flowers delivered to my door", 2)),
    ]
    static let needs = ["Reassurance when I’m anxious", "A goodnight every night", "Planning the next visit", "Surprises now and then",
                        "Space when I’m busy", "Long calls at weekends", "Little updates through the day", "Honesty, even when it’s hard",
                        "Being part of your plans", "Hearing that you’re proud of me", "Patience with the time difference", "Spontaneous video calls"]
    static let tips: [[String]] = [
        ["Leave notes in their Love notes jar", "Send a voice note with one thing you love about them", "Share a journal entry about them"],
        ["Plan a date from Date ideas", "Book a call with nothing else on", "Play a game together, start to finish"],
        ["Send a snap to their widget", "Post a little care package", "Have their favourite snack delivered"],
        ["Tick something off their to-do list", "Plan the next visit so they don’t have to", "Look after the pet when they’re busy"],
        ["Hold together before sleep", "Fall asleep on a call", "Count down to the next hug"],
    ]

    struct Result: Codable, Equatable { var p: [Int]; var n: [Int] }

    /// Points per language, 0…6 each.
    static func scores(_ r: Result) -> [Int] {
        var s = [0, 0, 0, 0, 0]
        for (i, pick) in r.p.enumerated() where i < questions.count { s[pick == 0 ? questions[i].0.1 : questions[i].1.1] += 1 }
        return s
    }
    static func top(_ r: Result) -> Int { let s = scores(r); return s.firstIndex(of: s.max() ?? 0) ?? 0 }
    static func decode(_ s: String?) -> Result? { s.flatMap { try? JSONDecoder().decode(Result.self, from: Data($0.utf8)) } }
}

struct LoveLanguageScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var taking = false
    @State private var picks: [Int] = []
    @State private var needs: Set<Int> = []
    @State private var theirs: LoveLanguage.Result?
    private static let key = "lovelang"

    var body: some View {
        let mine = LoveLanguage.decode(model.answers[Self.key])
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if taking || mine == nil { quiz } else if let mine { results(mine) }
            }
            .padding(24)
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("Love languages").navigationBarTitleDisplayMode(.inline)
        .task { await loadTheirs() }
    }

    @ViewBuilder private var quiz: some View {
        let q = LoveLanguage.questions
        if picks.count < q.count {
            ProgressView(value: Double(picks.count), total: Double(q.count)).tint(.usTint)
            Text("\(picks.count + 1) of \(q.count)").font(.footnote.weight(.semibold)).foregroundColor(.usInk2)
            Text("Which would make you feel more loved?").font(.feeling)
            ForEach(0..<2, id: \.self) { o in
                let text = o == 0 ? q[picks.count].0.0 : q[picks.count].1.0
                Button { withAnimation(.easeOut(duration: 0.2)) { picks.append(o) } } label: {
                    Text(text).font(.title3.weight(.medium)).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading).padding(.horizontal, 18)
                        .background(Color.usSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("option\(o)")
            }
            if !picks.isEmpty { Button("Back") { picks.removeLast() }.foregroundColor(.usTint) }
            Text("Answer for long distance and for when you’re together. \(model.who.partner.name) only sees your results once \(model.who.partner.they) \(model.who.partner.verb("has", "have")) done it too.")
                .font(.footnote).foregroundColor(.usInk2)
        } else {
            Text("What do you need most right now?").font(.feeling)
            Text("Pick up to three.").foregroundColor(.usInk2)
            ForEach(LoveLanguage.needs.indices, id: \.self) { i in
                ChoiceRow(title: LoveLanguage.needs[i], detail: "", selected: needs.contains(i)) {
                    if needs.contains(i) { needs.remove(i) } else if needs.count < 3 { needs.insert(i) }
                }
            }
            PrimaryButton("Save my answers") { save() }.disabled(needs.isEmpty).opacity(needs.isEmpty ? 0.45 : 1)
            Button("Back") { picks.removeLast() }.foregroundColor(.usTint)
        }
    }

    @ViewBuilder private func results(_ mine: LoveLanguage.Result) -> some View {
        let partner = model.who.partner
        bars("You", mine, model.who)
        if let theirs {
            bars(partner.name, theirs, partner)
            let top = LoveLanguage.top(theirs)
            VStack(alignment: .leading, spacing: 10) {
                Text("Ways to love \(partner.name)").font(.headline)
                Text("\(partner.name) feels most loved through \(LoveLanguage.names[top].lowercased()) \(LoveLanguage.emoji[top])").foregroundColor(.usInk2)
                ForEach(LoveLanguage.tips[top], id: \.self) { Label($0, systemImage: "heart").font(.subheadline) }
                if !theirs.n.isEmpty {
                    Text("\(partner.name) needs").font(.subheadline.weight(.semibold)).padding(.top, 6)
                    ForEach(theirs.n, id: \.self) { Text("• \(LoveLanguage.needs[$0])").font(.subheadline) }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(partner.soft, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            let same = Set(mine.n).intersection(theirs.n)
            if !same.isEmpty {
                Text("You both need: \(same.map { LoveLanguage.needs[$0].lowercased() }.joined(separator: ", ")) 💞").font(.subheadline).foregroundColor(.usInk2)
            }
        } else {
            Text("Waiting for \(partner.name) to take it. You’ll see \(partner.their) results here.").foregroundColor(.usInk2)
        }
        VStack(alignment: .leading, spacing: 4) {
            Text("You need").font(.subheadline.weight(.semibold))
            ForEach(mine.n, id: \.self) { Text("• \(LoveLanguage.needs[$0])").font(.subheadline) }
        }
        Button("Take it again") { picks = []; needs = []; taking = true }.foregroundColor(.usTint)
    }

    private func bars(_ who: String, _ r: LoveLanguage.Result, _ p: Person) -> some View {
        let s = LoveLanguage.scores(r)
        return VStack(alignment: .leading, spacing: 8) {
            Text(who).font(.headline).foregroundColor(p.ink)
            ForEach(s.indices.sorted { s[$0] > s[$1] }, id: \.self) { i in
                HStack(spacing: 8) {
                    Text(LoveLanguage.emoji[i]).frame(width: 24)
                    Text(LoveLanguage.names[i]).font(.subheadline).frame(width: 150, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(p.color.opacity(0.8)).frame(width: max(6, g.size.width * CGFloat(s[i]) / 6))
                    }
                    .frame(height: 10)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(who): \(LoveLanguage.names[i]) \(s[i]) of 6")
            }
        }
        .padding(16)
        .background(Color.usSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func save() {
        let r = LoveLanguage.Result(p: picks, n: needs.sorted())
        let json = String(data: (try? JSONEncoder().encode(r)) ?? Data(), encoding: .utf8) ?? ""
        model.answers[Self.key] = json
        taking = false
        Task {
            await fb?.answer(Self.key, json, notify: .other("lovelang", ""))
            await loadTheirs()
        }
    }

    private func loadTheirs() async {
        guard model.answers[Self.key] != nil else { return }
        if !Sync.isConfigured { theirs = LoveLanguage.Result(p: LoveLanguage.questions.indices.map { $0 % 2 }, n: [0, 2, 6]); return }   // demo partner
        theirs = LoveLanguage.decode(await fb?.partnerAnswer(Self.key))
    }
}
