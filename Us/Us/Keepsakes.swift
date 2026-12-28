import SwiftUI

@MainActor private var fb: FirebaseSync? { Sync.shared.backend as? FirebaseSync }

/// A push to the other phone at most every `minutes` for the same kind of thing, so a burst of notes is one buzz.
@MainActor func throttledMoment(_ key: String, minutes: Double, _ o: Outbound) {
    let d = UserDefaults.standard
    guard Date.now.timeIntervalSince1970 - d.double(forKey: key) > minutes * 60 else { return }
    d.set(Date.now.timeIntervalSince1970, forKey: key)
    Sync.shared.send(o)
}

extension AppModel {
    /// One note a day from the other person's jar.
    var jarReady: Bool {
        let theirs = notes.filter { $0.from != who }
        return theirs.contains { $0.openedAt == nil } && !theirs.contains { $0.openedAt.map(Calendar.current.isDateInToday) == true }
    }
}

// MARK: Love notes jar

struct LoveJarScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var draft = ""
    @State private var revealed: LoveNote?
    @FocusState private var typing: Bool
    private static let starters = ["Open when you miss me: ", "I love it when you ", "Remember when ", "A promise: ", "Today I thought about "]

    var body: some View {
        let partner = model.who.partner
        let theirs = model.notes.filter { $0.from != model.who }
        let waiting = theirs.filter { $0.openedAt == nil }
        let opened = theirs.filter { $0.openedAt != nil }.sorted { $0.openedAt! > $1.openedAt! }
        let mine = model.notes.filter { $0.from == model.who }.sorted { $0.at > $1.at }
        List {
            Section {
                VStack(spacing: 14) {
                    JarView(count: waiting.count, tint: partner.color).frame(height: 230)
                    Text(waiting.isEmpty ? "\(partner.name) hasn’t put any notes in your jar yet" : "\(waiting.count) note\(waiting.count == 1 ? "" : "s") from \(partner.name) waiting")
                        .font(.headline).multilineTextAlignment(.center)
                    if model.jarReady {
                        PrimaryButton("Open today’s note") { open(waiting) }
                    } else if !waiting.isEmpty {
                        Text("You’ve opened today’s note. Another one tomorrow 💌").font(.subheadline).foregroundColor(.usInk2)
                    }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(Self.starters, id: \.self) { s in Button { draft = s; typing = true } label: { Text(s.trimmingCharacters(in: .whitespaces)).chip() } } }
                }
                TextField("A little note for \(partner.name)", text: $draft, axis: .vertical).lineLimit(2...6).focused($typing)
                Button("Put it in \(partner.their) jar") { add() }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } header: { Text("Write for \(partner.name)") } footer: {
                Text("\(partner.name) opens one a day, picked at random, and you’ll know when \(partner.they) \(partner.verb("does", "do")). Write a few so the jar never runs empty.")
            }
            if !mine.isEmpty {
                Section("In \(partner.their) jar · \(mine.filter { $0.openedAt == nil }.count) waiting") {
                    ForEach(mine) { n in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(n.text)
                            Text(n.openedAt.map { "Opened \($0.formatted(.dateTime.day().month()))" } ?? "Not opened yet").font(.caption).foregroundColor(n.openedAt == nil ? .usInk3 : .usLive)
                        }
                        .swipeActions { if n.openedAt == nil { Button("Delete", role: .destructive) { delete(n) } } }
                    }
                }
            }
            if !opened.isEmpty {
                Section("Opened") {
                    ForEach(opened) { n in
                        Button { revealed = n } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(n.text).foregroundColor(.usInk).lineLimit(2)
                                Text(n.openedAt!.formatted(.dateTime.day().month())).font(.caption).foregroundColor(.usInk3)
                            }
                        }
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .tint(.usTint)
        .navigationTitle("Love notes jar")
        .sheet(item: $revealed) { NoteReveal(note: $0) }
    }

    private func open(_ waiting: [LoveNote]) {
        guard let n = waiting.randomElement(), let i = model.notes.firstIndex(where: { $0.id == n.id }) else { return }
        let now = Date.now
        model.notes[i].openedAt = now
        fb?.update("notes", id: n.id, ["openedAt": now])
        Sync.shared.send(.other("jaropen", ""))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        revealed = model.notes[i]
    }

    private func add() {
        let n = LoveNote(from: model.who, text: draft.trimmingCharacters(in: .whitespacesAndNewlines))
        model.notes.append(n)
        fb?.save("notes", n, id: n.id, new: true)
        throttledMoment("lastJarPush", minutes: 10, .other("jar", ""))
        draft = ""
        typing = false
    }

    private func delete(_ n: LoveNote) {
        model.notes.removeAll { $0.id == n.id }
        fb?.remove("notes", id: n.id)
    }
}

/// The note unfolds like paper.
private struct NoteReveal: View {
    let note: LoveNote
    @Environment(\.dismiss) private var dismiss
    @State private var open = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            VStack(alignment: .leading, spacing: 16) {
                Text("💌").font(.system(size: 40))
                Text(note.text).font(.system(size: 24, design: .serif)).foregroundColor(Color(white: 0.15)).fixedSize(horizontal: false, vertical: true)
                Text("From \(note.from.name) · written \(note.at.formatted(.dateTime.day().month()))").font(.footnote).foregroundColor(Color(white: 0.4))
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 1, green: 0.97, blue: 0.9), in: RoundedRectangle(cornerRadius: 6))
            .shadow(color: .black.opacity(0.15), radius: 16, y: 8)
            .rotation3DEffect(.degrees(open ? 0 : 88), axis: (x: 1, y: 0, z: 0), anchor: .top)
            .opacity(open ? 1 : 0)
            .padding(.horizontal, 24)
            Spacer()
            PrimaryButton("Keep it") { dismiss() }.padding(.horizontal, 24)
        }
        .padding(.vertical, 24)
        .background(Color.usBg.ignoresSafeArea())
        .onAppear { withAnimation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.2)) { open = true } }
    }
}

/// A glass jar with folded notes piled inside.
struct JarView: View {
    let count: Int
    let tint: Color
    private static let paper: [Color] = [Color(red: 1, green: 0.85, blue: 0.88), Color(red: 1, green: 0.95, blue: 0.75), Color(red: 0.85, green: 0.92, blue: 1),
                                         Color(red: 0.88, green: 1, blue: 0.88), Color(red: 0.95, green: 0.88, blue: 1)]

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.12)], startPoint: .leading, endPoint: .trailing))
                .overlay(RoundedRectangle(cornerRadius: 46, style: .continuous).stroke(Color.usInk3.opacity(0.5), lineWidth: 2))
                .frame(width: 170, height: 190)
            ZStack(alignment: .bottom) {
                ForEach(0..<min(count, 30), id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3).fill(Self.paper[i % Self.paper.count])
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(.black.opacity(0.08)))
                        .frame(width: 34, height: 20)
                        .rotationEffect(.degrees(Double((i * 47) % 50) - 25))
                        .offset(x: CGFloat((i % 4) * 30 - 45) + CGFloat((i * 13) % 9), y: -CGFloat(i / 4) * 17 - 14)
                }
            }
            .frame(width: 170, height: 190, alignment: .bottom)
            .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
            RoundedRectangle(cornerRadius: 8).fill(tint).frame(width: 128, height: 22).offset(y: -190)
            Text("💌").font(.system(size: 28)).offset(y: -84)
        }
        .frame(height: 220, alignment: .bottom)
        .accessibilityElement()
        .accessibilityLabel("Jar with \(count) notes")
    }
}

// MARK: Shared to-do lists

struct TodoScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var list = "Our list"
    @State private var draft = ""
    @State private var who: String?
    @State private var extraLists: [String] = []
    @State private var naming = false
    @State private var newList = ""
    @FocusState private var typing: Bool

    var body: some View {
        let partner = model.who.partner
        let lists = ["Our list"] + Array(Set(model.todos.map(\.list) + extraLists).subtracting(["Our list"])).sorted()
        let items = model.todos.filter { $0.list == list }
        let open = items.filter { $0.doneAt == nil }.sorted { $0.at < $1.at }
        let done = items.filter { $0.doneAt != nil }.sorted { $0.doneAt! > $1.doneAt! }
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(lists, id: \.self) { l in
                        let n = model.todos.filter { $0.list == l && $0.doneAt == nil }.count
                        Button { list = l } label: { Text(n > 0 ? "\(l) · \(n)" : l).chip(selected: list == l) }
                    }
                    Button { naming = true } label: { Image(systemName: "plus").chip() }.accessibilityLabel("New list")
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
            List {
                if open.isEmpty && done.isEmpty { Text("Nothing here yet. Add flights to book, visa papers, things to buy…").foregroundColor(.usInk2) }
                ForEach(open) { row($0, partner) }
                if !done.isEmpty { Section("Done · \(done.count)") { ForEach(done) { row($0, partner) } } }
            }
            .listStyle(.plain)
            HStack(spacing: 8) {
                Menu {
                    Button("Anyone") { who = nil }
                    Button("You") { who = model.who.rawValue }
                    Button(partner.name) { who = partner.rawValue }
                    Button("Both") { who = "both" }
                } label: {
                    Image(systemName: who == nil ? "person.crop.circle.badge.questionmark" : "person.crop.circle.fill").font(.system(size: 22))
                        .foregroundColor(who == nil ? .usInk2 : .usTint).frame(width: 40, height: 40)
                }
                .accessibilityLabel("Who does it")
                TextField("Add to \(list)", text: $draft).focused($typing).submitLabel(.done).onSubmit(add)
                    .padding(.horizontal, 14).frame(height: 40).background(Color.usSurface, in: Capsule())
                Button(action: add) { Image(systemName: "plus").font(.headline).foregroundColor(.usOnTint).frame(width: 40, height: 40).background(Color.usTint, in: Circle()) }
                    .accessibilityLabel("Add item")
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Color.usBg)
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("To-do lists")
        .alert("New list", isPresented: $naming) {
            TextField("e.g. Visit in March", text: $newList)
            Button("Cancel", role: .cancel) { newList = "" }
            Button("Make it") {
                let n = newList.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { extraLists.append(n); list = n }
                newList = ""
            }
        }
    }

    private func row(_ t: Todo, _ partner: Person) -> some View {
        Button { toggle(t) } label: {
            HStack(spacing: 12) {
                Image(systemName: t.doneAt == nil ? "circle" : "checkmark.circle.fill").font(.title3)
                    .foregroundColor(t.doneAt == nil ? .usInk3 : (t.doneBy ?? model.who).color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.text).strikethrough(t.doneAt != nil).foregroundColor(t.doneAt == nil ? .usInk : .usInk2)
                    let tag = [t.who.map { $0 == "both" ? "Both of you" : $0 == model.who.rawValue ? "You" : partner.name },
                               t.doneBy.map { "✓ \($0 == model.who ? "you" : $0.name)" }].compactMap { $0 }.joined(separator: " · ")
                    if !tag.isEmpty { Text(tag).font(.caption).foregroundColor(.usInk2) }
                }
                Spacer()
            }
        }
        .accessibilityLabel("\(t.text), \(t.doneAt == nil ? "to do" : "done")")
        .swipeActions { Button("Delete", role: .destructive) { delete(t) } }
    }

    private func add() {
        let text = draft.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let t = Todo(from: model.who, list: list, text: text, who: who)
        model.todos.append(t)
        fb?.save("todos", t, id: t.id, new: true)
        throttledMoment("lastTodoPush", minutes: 2, .other("todo", "added “\(text)” to \(list)"))
        draft = ""
    }

    private func toggle(_ t: Todo) {
        guard let i = model.todos.firstIndex(where: { $0.id == t.id }) else { return }
        let done = model.todos[i].doneAt == nil
        withAnimation {
            model.todos[i].doneAt = done ? .now : nil
            model.todos[i].doneBy = done ? model.who : nil
        }
        if done { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        fb?.update("todos", id: t.id, ["doneAt": model.todos[i].doneAt, "doneBy": model.todos[i].doneBy?.rawValue])
    }

    private func delete(_ t: Todo) {
        model.todos.removeAll { $0.id == t.id }
        fb?.remove("todos", id: t.id)
    }
}

// MARK: Journal: one shared journal for the two of you

enum JournalPrompts {
    static let all = [
        "What made you smile today?", "Something you wish you’d said to me today", "A small thing you’re grateful for",
        "What did you miss about us today?", "Describe today in three words", "Something that surprised you today",
        "What do you want to remember about this week?", "A place you went today, and what you noticed",
        "What are you looking forward to?", "Something you learned about yourself lately", "What felt hard today, and what helped?",
        "A song stuck in your head and why", "If I’d been there today, what would we have done?", "Something you’re proud of",
    ]
    static func today() -> String {
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        return all[(utc.ordinality(of: .day, in: .era, for: .now) ?? 0) % all.count]
    }
}

struct JournalScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var editing: JournalEntry?

    var body: some View {
        // ponytail: older private entries (from when there was a "Just me" tab) stay stored on this phone, just not shown
        let entries = model.journal.filter(\.shared).sorted { $0.at > $1.at }
        List {
            Section {
                Button { editing = JournalEntry(from: model.who, mood: "😊", prompt: JournalPrompts.today(), text: "", shared: true) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Today’s prompt").font(.caption.weight(.semibold)).foregroundColor(.usTint)
                        Text(JournalPrompts.today()).font(.system(size: 20, design: .serif)).foregroundColor(.usInk)
                    }
                    .padding(.vertical, 4)
                }
                .accessibilityLabel("Write about today’s prompt")
            }
            if entries.isEmpty {
                Text("What you both write shows up here.").foregroundColor(.usInk2)
            }
            ForEach(entries) { e in entry(e) }
        }
        .tint(.usTint)
        .navigationTitle("Journal")
        .toolbar {
            Button { editing = JournalEntry(from: model.who, mood: "😊", text: "", shared: true) } label: { Image(systemName: "square.and.pencil") }
                .accessibilityLabel("New entry")
        }
        .sheet(item: $editing) { JournalEditor(entry: $0) }
    }

    private func entry(_ e: JournalEntry) -> some View {
        let mine = e.from == model.who
        let loved = e.hearts?.contains(model.who.rawValue) == true
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(e.mood).font(.system(size: 28))
                VStack(alignment: .leading, spacing: 1) {
                    Text(mine ? "You" : e.from.name).font(.subheadline.weight(.semibold)).foregroundColor(e.from.ink)
                    Text(e.at.formatted(.dateTime.weekday(.wide).day().month().hour().minute())).font(.caption).foregroundColor(.usInk3)
                }
                Spacer()
                if e.shared {
                    if mine {
                        if let h = e.hearts, !h.isEmpty { Text("❤️").accessibilityLabel("Loved") }
                    } else {
                        Button { heart(e) } label: { Image(systemName: loved ? "heart.fill" : "heart").foregroundColor(.usTint) }
                            .buttonStyle(.plain).accessibilityLabel(loved ? "Unlove" : "Love this")
                    }
                }
            }
            if let p = e.prompt { Text(p).font(.subheadline.italic()).foregroundColor(.usInk2) }
            Text(e.text)
        }
        .padding(.vertical, 6)
        .contextMenu {
            if mine {
                Button { editing = e } label: { Label("Edit", systemImage: "pencil") }
                Button(role: .destructive) { delete(e) } label: { Label("Delete", systemImage: "trash") }
            }
        }
        .swipeActions {
            if mine {
                Button(role: .destructive) { delete(e) } label: { Label("Delete", systemImage: "trash") }
                Button { editing = e } label: { Label("Edit", systemImage: "pencil") }.tint(.usTint)
            }
        }
    }

    private func heart(_ e: JournalEntry) {
        guard let i = model.journal.firstIndex(where: { $0.id == e.id }) else { return }
        var h = e.hearts ?? []
        if h.contains(model.who.rawValue) { h.removeAll { $0 == model.who.rawValue } } else { h.append(model.who.rawValue); UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        model.journal[i].hearts = h
        fb?.update("journal", id: e.id, ["hearts": h])
        if h.contains(model.who.rawValue) { Sync.shared.send(.other("journalheart", "")) }
    }

    private func delete(_ e: JournalEntry) {
        model.journal.removeAll { $0.id == e.id }
        if e.shared { fb?.remove("journal", id: e.id) }
    }
}

struct JournalEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var entry: JournalEntry
    @FocusState private var typing: Bool
    private static let moods = ["😊", "🥰", "😌", "🤩", "😴", "🥺", "😢", "😤", "🤒", "🫠"]

    var body: some View {
        NavigationStack {
            Form {
                Section("How are you?") {
                    HStack(spacing: 2) {
                        ForEach(Self.moods, id: \.self) { m in
                            Button { entry.mood = m } label: {
                                Text(m).font(.system(size: 22)).frame(maxWidth: .infinity).frame(height: 40)
                                    .background(entry.mood == m ? Color.usTint.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Section {
                    if let p = entry.prompt {
                        HStack { Text(p).italic().foregroundColor(.usInk2); Spacer(); Button { entry.prompt = nil } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.usInk3) } }
                    }
                    TextField("Write anything", text: $entry.text, axis: .vertical).lineLimit(6...20).focused($typing)
                } footer: {
                    Text("\(model.who.partner.name) can read it and send a ❤️.")
                }
            }
            .tint(.usTint)
            .navigationTitle(model.journal.contains { $0.id == entry.id } ? "Edit entry" : "New entry").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(entry.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { typing = true }
        }
    }

    private func save() {
        entry.text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.shared = true
        let isNew = !model.journal.contains { $0.id == entry.id }
        if let i = model.journal.firstIndex(where: { $0.id == entry.id }) { model.journal[i] = entry } else { model.journal.insert(entry, at: 0) }
        fb?.save("journal", entry, id: entry.id, new: isNew)
        if isNew { Sync.shared.send(.other("journal", "")) }
        dismiss()
    }
}
