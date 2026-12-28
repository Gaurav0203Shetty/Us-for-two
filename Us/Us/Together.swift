import SwiftUI
import PencilKit
import PhotosUI
import UserNotifications

/// Phase 3 extras, inside Us: question of the day, a shared drawing, memories.
struct TogetherSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var asTab = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { PetHome() } label: { PetCard() }
                        .badge(model.petNeedsYou ? 1 : 0)
                        .accessibilityLabel("Pets")
                }
                Section("Right now") {
                    link("Hold", "hand.point.up.left", "Thumbs down together, feel a heartbeat") { HoldScreen() }
                    link("Check in", "heart.text.square", "How you really are, and what would help") { CheckInSheet() }
                }
                Section("Talk & play") {
                    link("Games", "gamecontroller", "Eight games, one turn whenever you like", badge: model.gamesMyTurn) { GamesScreen() }
                    link("Question of the day", "questionmark.bubble", "Answer, then see theirs") { QuestionScreen() }
                    link("Quizzes", "checklist", "Answer privately, compare once you’re both done") { QuizListScreen() }
                    link("Love languages", "heart.circle", "How you each feel loved, and what you need") { LoveLanguageScreen() }
                    link("Date ideas", "sparkles", "Dates made for being apart") { DateIdeasScreen() }
                }
                Section("Just us") {
                    link("Love notes jar", "envelope.open", "Fill their jar; open one of yours a day", badge: model.jarReady ? 1 : 0) { LoveJarScreen() }
                    link("Journal", "book.closed", "Private, or shared with each other") { JournalScreen() }
                    link("Thought board", "square.on.square.dashed", "Notes and scribbles, anywhere") { ThoughtBoard() }
                }
                Section("Plans & memories") {
                    link("To-do lists", "checkmark.circle", "Flights, visas, things to buy") { TodoScreen() }
                    link("Places to go", "mappin.and.ellipse", "Spots in each other’s cities") { SpotsScreen() }
                    link("Memories", "photo.on.rectangle", "Photos and notes on a timeline") { MemoriesScreen() }
                }
            }
            .tint(.usTint)
            .navigationTitle("Together")
            .toolbar { if !asTab { Button("Done") { dismiss() } } }
        }
    }

    private func link<D: View>(_ title: String, _ icon: String, _ detail: String, badge: Int = 0, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail).font(.caption).foregroundColor(.usInk2)
                }
            } icon: { Image(systemName: icon).foregroundColor(.usTint) }
            .padding(.vertical, 4)
        }
        .badge(badge)
        .accessibilityLabel(title)
    }
}

extension AppModel {
    var petNeedsYou: Bool { pets.contains { PetRules.needsCare(PetRules.advance($0, to: .now)) } }
    /// Red dots: the Together tab, and (with unread chat) the app icon.
    var togetherBadge: Int { gamesMyTurn + (jarReady ? 1 : 0) + (petNeedsYou ? 1 : 0) }
    var appBadge: Int { unread.count + togetherBadge }

    static func setIconBadge(_ n: Int) {
        if #available(iOS 17, *) { UNUserNotificationCenter.current().setBadgeCount(n) } else { UIApplication.shared.applicationIconBadgeNumber = n }
    }
}

enum Questions {
    static let all = [
        "What’s one small thing I did that made you smile recently?", "Where should our next trip together be?",
        "What song reminds you of us?", "What’s something you’ve never told me?", "What did you dream about last night?",
        "What’s your favourite memory of us so far?", "If we had a free day together tomorrow, what would we do?",
        "What’s something you’re proud of this week?", "What food should we cook together next time?",
        "What’s a habit of mine you secretly like?", "What would your perfect Sunday look like?",
        "What’s one thing you want us to try this year?", "What made you laugh today?",
        "Which moment would you relive with me?", "What’s something you’re looking forward to?",
        "What do you miss most when we’re apart?", "What’s a film we should watch at the same time?",
        "What’s the best advice you’ve ever been given?", "Where do you see us in five years?",
        "What’s one thing that always calms you down?", "What’s your comfort food?",
        "What should our song be?", "What’s a place in your city you want to show me?",
        "What’s something new you learned recently?", "How can I support you better this week?",
        "What’s a small luxury you love?", "What’s your earliest memory?", "What’s a tradition you want us to start?",
        "What’s the nicest thing a stranger has done for you?", "What do you love about where you live?",
    ]

    static func key(_ d: Date = .now) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC"); return f.string(from: d)   // same day for both phones, wherever they are
    }

    static func today(_ d: Date = .now) -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!   // same question on both phones, matching key()
        return all[(utc.ordinality(of: .day, in: .era, for: d) ?? 0) % all.count]
    }
}

struct QuestionScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var draft = ""
    @State private var theirs: String?

    var body: some View {
        let partner = model.who.partner
        let key = Questions.key()
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(Questions.today()).font(.feeling)
                if let mine = model.answers[key] {
                    VStack(alignment: .leading, spacing: 6) { Text("You").font(.footnote.weight(.semibold)).foregroundColor(model.who.ink); Text(mine) }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(partner.name).font(.footnote.weight(.semibold)).foregroundColor(partner.ink)
                        Text(theirs ?? "Waiting for \(partner.name) to answer.").foregroundColor(theirs == nil ? .usInk2 : .usInk)
                    }
                } else {
                    TextField("Your answer", text: $draft, axis: .vertical).lineLimit(3...8)
                        .padding(12).background(Color.usSurface, in: RoundedRectangle(cornerRadius: Radius.field))
                    PrimaryButton("Answer") { Task { await answer(key) } }.disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    Text("You’ll see \(partner.name)’s answer once you’ve both answered.").font(.footnote).foregroundColor(.usInk2)
                }
            }
            .padding(24)
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("Question of the day")
        .task { if model.answers[key] != nil { theirs = await (Sync.shared.backend as? FirebaseSync)?.partnerAnswer(key) } }
    }

    private func answer(_ key: String) async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        model.answers[key] = text
        guard let fb = Sync.shared.backend as? FirebaseSync else { return }
        await fb.answer(key, text)
        theirs = await fb.partnerAnswer(key)
    }
}

struct CanvasView: UIViewRepresentable {
    let canvas: PKCanvasView
    let changed: (Data) -> Void

    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput
        canvas.backgroundColor = .clear
        canvas.delegate = context.coordinator
        context.coordinator.picker.setVisible(true, forFirstResponder: canvas)
        context.coordinator.picker.addObserver(canvas)
        canvas.becomeFirstResponder()
        return canvas
    }

    func updateUIView(_ v: PKCanvasView, context: Context) {}

    /// Leaving the screen: save what's there right away and put the pens away (they used to stay on screen).
    static func dismantleUIView(_ v: PKCanvasView, coordinator: Coordinator) {
        coordinator.flush(v)
        coordinator.picker.setVisible(false, forFirstResponder: v)
        coordinator.picker.removeObserver(v)
        v.resignFirstResponder()
    }
    func makeCoordinator() -> Coordinator { Coordinator(changed) }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let changed: (Data) -> Void
        let picker = PKToolPicker()   // one per canvas, kept for its whole life
        private var pending: DispatchWorkItem?

        func flush(_ v: PKCanvasView) {
            guard pending != nil else { return }
            pending?.cancel(); pending = nil
            changed(v.drawing.dataRepresentation())
        }
        init(_ c: @escaping (Data) -> Void) { changed = c }

        /// Saves 1.5 s after the last stroke so the other phone isn't flooded.
        func canvasViewDrawingDidChange(_ v: PKCanvasView) {
            pending?.cancel()
            let data = v.drawing.dataRepresentation(), changed = changed
            let w = DispatchWorkItem { changed(data) }
            pending = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: w)
        }
    }
}

// MARK: Memories: photos and notes by date, with "on this day"

struct MemoriesScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var adding = false
    @State private var viewing: MediaItem?

    var body: some View {
        List {
            if model.memories.isEmpty { Text("Add a photo or a note to start your timeline.").foregroundColor(.usInk2) }
            ForEach(model.memories.sorted { $0.date > $1.date }) { m in
                VStack(alignment: .leading, spacing: 8) {
                    Text(m.date.formatted(.dateTime.day().month(.wide).year())).font(.footnote.weight(.semibold)).foregroundColor(m.owner.ink)
                    if let f = m.file, let img = UIImage(contentsOfFile: SnapFiles.url(f).path) {
                        Image(uiImage: img).resizable().scaledToFill().frame(maxHeight: 260).clipShape(RoundedRectangle(cornerRadius: Radius.card))
                            .contentShape(Rectangle())
                            .onTapGesture { viewing = MediaItem(id: m.id, url: SnapFiles.url(f), video: false) }
                            .accessibilityElement().accessibilityLabel("Memory photo").accessibilityAddTraits(.isButton)
                            .accessibilityAction { viewing = MediaItem(id: m.id, url: SnapFiles.url(f), video: false) }
                    }
                    if !m.note.isEmpty { Text(m.note) }
                }
                .padding(.vertical, 6)
                .swipeActions { if m.owner == model.who { Button(role: .destructive) { delete(m) } label: { Label("Delete", systemImage: "trash") } } }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.usBg.ignoresSafeArea())
        .foregroundColor(.usInk)
        .navigationTitle("Memories")
        .toolbar { Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add memory").foregroundColor(.usTint) }
        .sheet(isPresented: $adding) { AddMemorySheet() }
        .fullScreenCover(item: $viewing) { MediaViewer(items: photos, start: $0.id) }
    }

    /// The timeline's photos, newest first like the list, for swiping through full screen.
    private var photos: [MediaItem] {
        model.memories.sorted { $0.date > $1.date }.compactMap { m in m.file.map { MediaItem(id: m.id, url: SnapFiles.url($0), video: false) } }
    }

    private func delete(_ m: Memory) {
        model.memories.removeAll { $0.id == m.id }
        (Sync.shared.backend as? FirebaseSync)?.remove("memories", id: m.id)
    }
}

struct AddMemorySheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var item: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var note = ""
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            Form {
                PhotosPicker(selection: $item, matching: .images) {
                    if let image { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220) }
                    else { Label("Pick a photo", systemImage: "photo") }
                }
                .onChange(of: item) { i in Task { if let d = try? await i?.loadTransferable(type: Data.self) { image = UIImage(data: d) } } }
                TextField("A few words", text: $note, axis: .vertical).lineLimit(2...6)
                DatePicker("When", selection: $date, displayedComponents: .date)
            }
            .tint(.usTint)
            .navigationTitle("New memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add") { add() }.disabled(image == nil && note.isEmpty) }
            }
        }
    }

    private func add() {
        var m = Memory(owner: model.who, date: date, note: note)
        if let jpg = image?.jpegData(compressionQuality: 0.8) {
            let f = "memories/\(m.id.uuidString).jpg"
            try? FileManager.default.createDirectory(at: SnapFiles.url(f).deletingLastPathComponent(), withIntermediateDirectories: true)
            try? jpg.write(to: SnapFiles.url(f))
            m.file = f
        }
        model.memories.append(m)
        (Sync.shared.backend as? FirebaseSync)?.addMemory(m)
        dismiss()
    }
}

extension AppModel {
    /// A memory from this day in an earlier year, for the Us screen.
    var onThisDay: Memory? {
        let cal = Calendar.current, now = Date.now
        return memories.first {
            cal.component(.month, from: $0.date) == cal.component(.month, from: now) && cal.component(.day, from: $0.date) == cal.component(.day, from: now)
                && cal.component(.year, from: $0.date) < cal.component(.year, from: now)
        }
    }
}

// MARK: Thought board: notes and scribbles placed anywhere, both can move and react

struct ThoughtBoard: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var writing = false
    @State private var scribbling = false
    @State private var newest: UUID?
    static let size = CGSize(width: 1400, height: 1800)
    static let reactions = ["❤️", "😂", "🥺", "😮", "🔥"]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView([.horizontal, .vertical]) {
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in   // dotted paper
                        for x in stride(from: 12.0, to: size.width, by: 28) {
                            for y in stride(from: 12.0, to: size.height, by: 28) {
                                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(.usInk3.opacity(0.35)))
                            }
                        }
                    }
                    Color.clear.frame(width: 1, height: 1).position(x: Self.size.width / 2, y: Self.size.height / 2).id("middle")
                    if model.board.isEmpty {
                        Text("Tap + to put a thought anywhere.\nDrag it around. Long-press to react.")
                            .multilineTextAlignment(.center).foregroundColor(.usInk2)
                            .position(x: Self.size.width / 2, y: Self.size.height / 2)
                    }
                    ForEach(model.board) { t in
                        card(t).position(x: t.x, y: t.y).id(t.id)
                    }
                }
                .frame(width: Self.size.width, height: Self.size.height)
            }
            .onAppear {
                if let id = model.board.last?.id { proxy.scrollTo(id, anchor: .center) } else { proxy.scrollTo("middle", anchor: .center) }
            }
            .onChange(of: newest) { id in if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } } }
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle("Thought board")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button { writing = true } label: { Label("Write", systemImage: "text.cursor") }
                Button { scribbling = true } label: { Label("Scribble", systemImage: "scribble") }
            } label: { Image(systemName: "plus") }
            .accessibilityLabel("Add thought").foregroundColor(.usTint)
        }
        .sheet(isPresented: $writing) { WriteThoughtSheet { add(Thought(from: model.who, text: $0, x: 0, y: 0)) } }
        .sheet(isPresented: $scribbling) { ScribbleSheet { add(Thought(from: model.who, ink: $0, x: 0, y: 0)) } }
    }

    private func card(_ t: Thought) -> some View {
        ThoughtCard(t: t, mine: t.from == model.who, image: t.ink.flatMap { Self.image($0, scheme) },
                    moved: { d in
                        var m = t
                        m.x = min(max(t.x + d.width, 60), Self.size.width - 60)
                        m.y = min(max(t.y + d.height, 60), Self.size.height - 60)
                        put(m)
                    },
                    react: { react(t, $0) }, delete: { delete(t) })
    }

    private static func image(_ data: Data, _ scheme: ColorScheme) -> UIImage? {
        guard let d = try? PKDrawing(data: data), !d.bounds.isEmpty else { return nil }
        var img: UIImage?
        UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light).performAsCurrent { img = d.image(from: d.bounds.insetBy(dx: -8, dy: -8), scale: 2) }
        return img
    }

    // ponytail: new thoughts land near the middle; placing at the visible spot needs scroll-offset tracking.
    private func add(_ t: Thought) {
        var t = t
        t.x = Self.size.width / 2 + .random(in: -160...160)
        t.y = Self.size.height / 2 + .random(in: -220...220)
        model.board.append(t)
        let fb = Sync.shared.backend as? FirebaseSync
        fb?.saveThought(t, new: true)
        fb?.send(.thought)
        newest = t.id
    }

    private func put(_ t: Thought) {
        guard let i = model.board.firstIndex(where: { $0.id == t.id }) else { return }
        model.board[i] = t
        (Sync.shared.backend as? FirebaseSync)?.saveThought(t, new: false)
    }

    /// Same emoji again takes the reaction back.
    private func react(_ t: Thought, _ e: String) {
        var r = t
        r.reactions[model.who.rawValue] = t.reactions[model.who.rawValue] == e ? nil : e
        put(r)
        if r.reactions[model.who.rawValue] != nil && t.from != model.who { (Sync.shared.backend as? FirebaseSync)?.send(.reacted(e)) }
    }

    private func delete(_ t: Thought) {
        model.board.removeAll { $0.id == t.id }
        (Sync.shared.backend as? FirebaseSync)?.deleteThought(t.id)
    }
}

private struct WriteThoughtSheet: View {
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            TextField("What’s on your mind?", text: $text, axis: .vertical).lineLimit(3...10)
                .focused($focused).padding(20)
                .frame(maxHeight: .infinity, alignment: .top)
                .navigationTitle("New thought").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Put it") { done(text.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() }
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .onAppear { focused = true }
        }
        .presentationDetents([.medium])
        .tint(.usTint)
    }
}

private struct ScribbleSheet: View {
    let done: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var canvas = PKCanvasView()

    var body: some View {
        NavigationStack {
            CanvasView(canvas: canvas) { _ in }
                .background(Color.usSurface)
                .navigationTitle("Scribble").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Put it") { if !canvas.drawing.bounds.isEmpty { done(canvas.drawing.dataRepresentation()) }; dismiss() }
                    }
                }
        }
        .tint(.usTint)
    }
}

/// One note or scribble. Its own view so a drag only redraws this card (smooth), sized to its content.
private struct ThoughtCard: View {
    let t: Thought
    let mine: Bool
    let image: UIImage?
    let moved: (CGSize) -> Void
    let react: (String) -> Void
    let delete: () -> Void
    @GestureState private var drag = CGSize.zero

    var body: some View {
        let lifted = drag != .zero
        VStack(alignment: .leading, spacing: 8) {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: 200, maxHeight: 200)
            } else {
                // Ideal width = one line, capped at 220: short notes stay small, long ones wrap.
                Text(t.text).font(.body)
                    .frame(maxWidth: 220, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
            }
            HStack(spacing: 6) {
                Text(mine ? "You" : t.from.name).font(.caption2.weight(.semibold)).foregroundColor(t.from.ink)
                if !t.reactions.isEmpty {
                    Text(t.reactions.values.sorted().joined()).font(.caption)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Color.usSurface.opacity(0.8), in: Capsule())
                }
            }
        }
        .padding(12)
        .background(t.from.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(lifted ? 0.22 : 0.08), radius: lifted ? 14 : 6, y: lifted ? 8 : 3)
        .scaleEffect(lifted ? 1.05 : 1)
        .rotationEffect(.degrees(lifted ? 0 : Double(Int(t.id.uuid.0) % 7) - 3))   // a little hand-placed tilt, stable per thought
        .offset(drag)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: lifted)
        // High priority so dragging a card moves the card, not the board underneath it.
        .highPriorityGesture(DragGesture(minimumDistance: 4)
            .updating($drag) { v, s, _ in s = v.translation }
            .onEnded { moved($0.translation) })
        .contextMenu {
            ForEach(ThoughtBoard.reactions, id: \.self) { e in Button(e) { react(e) } }
            if mine { Button(role: .destructive) { delete() } label: { Label("Delete", systemImage: "trash") } }
        }
    }
}
