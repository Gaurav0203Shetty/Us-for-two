import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage
import FirebaseMessaging
import WidgetKit
import os

private let log = Logger(subsystem: "com.example.Us", category: "sync")

/// Completion for Firestore writes: a refused write is logged instead of vanishing.
private func logged(_ what: String) -> (Error?) -> Void {
    { e in if let e { log.error("\(what, privacy: .public) failed: \(e.localizedDescription, privacy: .public)") } }
}

/// An unreadable document (usually the other phone on a newer build) is logged, not silently dropped.
private func decodeAll<T: Decodable>(_ docs: [QueryDocumentSnapshot], _: T.Type) -> [T] {
    docs.compactMap { d in
        do { return try d.data(as: T.self) }
        catch { log.error("\(d.reference.path, privacy: .public) unreadable: \(String(describing: error), privacy: .public)"); return nil }
    }
}

/// Firestore + Storage transport for the two-person pair. Only active when GoogleService-Info.plist is bundled.
@MainActor final class FirebaseSync: SyncBackend {
    private let db = Firestore.firestore()
    private var listeners: [ListenerRegistration] = []
    private var lastMoment: DocumentReference?
    private(set) var uid: String?
    private var partnerUid: String?
    private(set) var pairId: String? = UserDefaults.standard.string(forKey: "pairId")
    var onPaired: (() -> Void)?

    /// Two-phone tests run against local emulators (`-emulator`) so they never touch the live project.
    static func useEmulatorsIfAsked() {
        guard ProcessInfo.processInfo.arguments.contains("-emulator") else { return }
        Auth.auth().useEmulator(withHost: "127.0.0.1", port: 9099)
        let s = Firestore.firestore().settings
        s.host = "127.0.0.1:8080"; s.isSSLEnabled = false; s.cacheSettings = MemoryCacheSettings()
        Firestore.firestore().settings = s
        Storage.storage().useEmulator(withHost: "127.0.0.1", port: 9199)
    }

    init() {
        // A fresh install inherits the last install's user from the Keychain, which would silently
        // reattach to an old pair while setup makes a new one. Start clean; pairing makes the new link.
        // Only a genuinely fresh install (nothing set up yet); an app update keeps its user.
        let d = UserDefaults.standard
        if !d.bool(forKey: "signedInThisInstall") {
            if !d.bool(forKey: "setupDone") && d.string(forKey: "myName") == nil { try? Auth.auth().signOut() }
            d.set(true, forKey: "signedInThisInstall")
        }
        Task {
            do { uid = try await Auth.auth().signInAnonymously().user.uid }
            catch { log.error("sign-in failed: \(error.localizedDescription, privacy: .public)") }
            if let token = pendingToken { saveToken(token) }
            restorePlaces()
            if pairId != nil { listen() } else { watchForPair() }
        }
    }

    /// The token can arrive (via MessagingDelegate) before anonymous sign-in finishes; keep it until then.
    private var pendingToken: String?

    func saveToken(_ token: String) {
        guard let uid else { pendingToken = token; return }
        db.document("tokens/\(uid)").setData(["fcm": token])
    }

    // MARK: Saved places: private to this person (users/{uid}), never shown to the partner

    func savePlaces(_ data: Data) {
        guard let uid, let json = String(data: data, encoding: .utf8) else { return }
        db.document("users/\(uid)").setData(["places": json], merge: true)
    }

    private func restorePlaces() {
        guard let uid, UserDefaults.standard.data(forKey: "savedPlaces") == nil else { return }
        db.document("users/\(uid)").getDocument { snap, _ in
            guard let json = snap?.get("places") as? String else { return }
            UserDefaults.standard.set(Data(json.utf8), forKey: "savedPlaces")
        }
    }

    // MARK: Pairing: one code, single use, 24 h

    func createCode(_ code: String, me: Person) {
        guard let uid else { return }
        let d = UserDefaults.standard
        db.document("codes/\(code)").setData(["uid": uid, "person": me.rawValue,
                                             "name": d.string(forKey: "myName") ?? "", "pronouns": d.string(forKey: "myPronouns") ?? "they",
                                             "expiresAt": Timestamp(date: .now.addingTimeInterval(24 * 3600 - 60))]) { [weak self] e in
            // Someone else's (or an old login's) code: make a fresh one so the code on screen always works.
            guard let e else { return }
            log.error("code \(code, privacy: .public) refused: \(e.localizedDescription, privacy: .public); making a new one")
            let fresh = String((0..<6).map { _ in "ABCDEFGHJKMNPQRSTUVWXYZ23456789".randomElement()! })
            UserDefaults.standard.set(fresh, forKey: "myCode")
            Task { @MainActor in self?.createCode(fresh, me: me) }
        }
    }

    /// Joins the partner's code. Pair id = code; the code doc is deleted in the same batch so it works once.
    func join(_ code: String) async throws {
        guard let uid else { throw URLError(.userAuthenticationRequired) }
        let codeDoc = try await db.document("codes/\(code)").getDocument()
        guard let owner = codeDoc.get("uid") as? String, let theirs = codeDoc.get("person") as? String else { throw URLError(.fileDoesNotExist) }
        let batch = db.batch()
        batch.setData(["members": [owner, uid]], forDocument: db.document("pairs/\(code)"))
        batch.deleteDocument(db.document("codes/\(code)"))
        try await batch.commit()
        UserDefaults.standard.set(theirs == "partnerA" ? "partnerB" : "partnerA", forKey: "me")
        UserDefaults.standard.set(codeDoc.get("name") as? String, forKey: "partnerName")
        UserDefaults.standard.set(codeDoc.get("pronouns") as? String, forKey: "partnerPronouns")
        paired(code)
    }

    /// The code creator learns about the pair when the partner joins.
    private func watchForPair() {
        guard let uid else { return }
        listeners.append(db.collection("pairs").whereField("members", arrayContains: uid).addSnapshotListener { [weak self] snap, _ in
            guard let doc = snap?.documents.first else { return }
            Task { @MainActor in self?.paired(doc.documentID) }
        })
    }

    private func paired(_ id: String) {
        guard pairId != id else { return }
        lastPushed = nil   // first upload after pairing always goes through
        log.info("paired \(id, privacy: .public) as \(self.uid ?? "nil", privacy: .public)")
        pairId = id
        UserDefaults.standard.set(id, forKey: "pairId")
        if UserDefaults.standard.string(forKey: "me") == nil { UserDefaults.standard.set(Person.me.rawValue, forKey: "me") }
        listeners.forEach { $0.remove() }
        listeners = []
        listen()
        onPaired?()
    }

    // MARK: Listening

    private func listen() {
        guard let pairId, let uid else { return }
        let pair = db.document("pairs/\(pairId)")
        // Right after joining, the server can refuse the first listen before it counts us as a member,
        // and a refused listener stops for good. Reconnect instead of going quiet.
        let retry: @Sendable (Error?) -> Void = { [weak self] err in
            guard let err else { return }
            log.error("listener refused, reconnecting: \(err.localizedDescription, privacy: .public)")
            Task { @MainActor in self?.relisten() }
        }
        listeners.append(pair.addSnapshotListener { [weak self] snap, err in
            retry(err)
            guard let snap else { return }
            Task { @MainActor in
                guard let self else { return }
                if !snap.exists { self.remotelyUnpaired(); return }
                self.partnerUid = (snap.get("members") as? [String])?.first { $0 != uid }
                // Whole seconds: a server round trip nudges dates by nanoseconds, and comparing the raw values
                // made both phones re-upload "changed" dates to each other thousands of times a minute.
                if let raw = snap.get("pair") as? [String: Any], var p = { () -> PairState? in
                    do { return try Firestore.Decoder().decode(PairState.self, from: raw) }
                    catch { log.error("pair unreadable: \(String(describing: error), privacy: .public)"); return nil }
                }() {
                    p.visitDate = p.visitDate.map { Date(timeIntervalSince1970: $0.timeIntervalSince1970.rounded()) }
                    let mine = AppModel.shared.pair.visitDate.map { $0.timeIntervalSince1970.rounded() }
                    if p.visitDate?.timeIntervalSince1970 != mine || p.lastTogether != AppModel.shared.pair.lastTogether {
                        // Taken from the server, so not sent back: echoing it made both phones swap their two
                        // visit dates forever, and that flood held every other write (chat included) in the queue.
                        self.lastPushed?.pair = p
                        AppModel.shared.pair = p
                    }
                }
                self.listenPartner()
            }
        })
        listeners.append(pair.collection("memories").addSnapshotListener { [weak self] snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let list = decodeAll(docs, Memory.self)
            Task { @MainActor in
                for m in list where m.file != nil && !FileManager.default.fileExists(atPath: SnapFiles.url(m.file!).path) {
                    let url = SnapFiles.url(m.file!)
                    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    await Self.download("pairs/\(pairId)/memories/\(url.lastPathComponent)", to: url)
                }
                if list != AppModel.shared.memories { AppModel.shared.memories = list }
                _ = self
            }
        })
        listeners.append(pair.collection("board").addSnapshotListener { snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let list = decodeAll(docs, Thought.self).sorted { $0.at < $1.at }
            Task { @MainActor in if list != AppModel.shared.board { AppModel.shared.board = list } }
        })
        listeners.append(pair.collection("games").addSnapshotListener { snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let list = decodeAll(docs, Game.self).sorted { $0.at < $1.at }
            Task { @MainActor in if list != AppModel.shared.games { AppModel.shared.games = list } }
        })
        listeners.append(pair.collection("spots").addSnapshotListener { snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let list = decodeAll(docs, Spot.self).sorted { $0.at < $1.at }
            Task { @MainActor in if list != AppModel.shared.spots { AppModel.shared.spots = list } }
        })
        listeners.append(pair.collection("notes").addSnapshotListener { snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let list = decodeAll(docs, LoveNote.self).sorted { $0.at < $1.at }
            Task { @MainActor in if list != AppModel.shared.notes { AppModel.shared.notes = list } }
        })
        listeners.append(pair.collection("todos").addSnapshotListener { snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let list = decodeAll(docs, Todo.self).sorted { $0.at < $1.at }
            Task { @MainActor in if list != AppModel.shared.todos { AppModel.shared.todos = list } }
        })
        listeners.append(pair.collection("dates").addSnapshotListener { snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let list = decodeAll(docs, DateDone.self).sorted { $0.at < $1.at }
            Task { @MainActor in if list != AppModel.shared.datesDone { AppModel.shared.datesDone = list } }
        })
        listeners.append(pair.collection("journal").addSnapshotListener { snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let shared = decodeAll(docs, JournalEntry.self)
            Task { @MainActor in
                let m = AppModel.shared   // private entries never leave this phone; keep them next to the shared ones
                let list = (m.journal.filter { !$0.shared && $0.from == m.who } + shared).sorted { $0.at > $1.at }
                if list != m.journal { m.journal = list }
            }
        })
        listeners.append(pair.collection("pets").addSnapshotListener { snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let list = decodeAll(docs, Pet.self).sorted { $0.born < $1.born }
            let home = list.filter { $0.forest == nil }, gone = list.filter { $0.forest != nil }.sorted { $0.forest! < $1.forest! }
            Task { @MainActor in
                let m = AppModel.shared
                let new = gone.filter { g in !m.forest.contains { $0.id == g.id } }
                if gone != m.forest { m.forest = gone }
                for g in new { Task { await m.leaveEgg(from: g) } }   // whoever hears first leaves it; the other finds it there
                if home != m.pets { m.pets = home; PetNotify.schedule(home) }
            }
        })
        listeners.append(pair.collection("messages").order(by: "at").limit(toLast: 300).addSnapshotListener { [weak self] snap, err in
            retry(err)
            guard let docs = snap?.documents else { return }
            let msgs = docs.compactMap { d -> Message? in
                do { return try d.data(as: Message.self) }
                catch { log.error("message \(d.documentID, privacy: .public) unreadable: \(String(describing: error), privacy: .public)"); return nil }
            }
            Task { @MainActor in await self?.received(msgs) }
        })
    }

    private var relistening = false

    private func relisten() {
        guard !relistening else { return }
        relistening = true
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            relistening = false
            listeners.forEach { $0.remove() }
            listeners = []
            partnerListening = false
            listen()
        }
    }

    private var partnerListening = false

    private func listenPartner() {
        guard !partnerListening, let pairId, let partnerUid else { return }
        partnerListening = true
        let base = db.document("pairs/\(pairId)")
        listeners.append(base.collection("people").document(partnerUid).addSnapshotListener { [weak self] snap, _ in
            guard let snap, snap.exists else { return }
            let p: PersonState
            do { p = try snap.data(as: PersonState.self) }
            catch { return log.error("partner unreadable: \(String(describing: error), privacy: .public)") }
            Task { @MainActor in await self?.receivedPartner(p) }
        })
        listeners.append(base.collection("events").document(partnerUid).addSnapshotListener { snap, _ in
            struct List: Decodable { let list: [Event] }
            guard let snap, snap.exists else { return }
            let l: List
            do { l = try snap.data(as: List.self) }
            catch { return log.error("partner events unreadable: \(String(describing: error), privacy: .public)") }
            Task { @MainActor in
                let m = AppModel.shared
                m.events = m.events.filter { $0.owner == m.who } + l.list
            }
        })
    }

    private var fetchingSnap: Date?
    private func receivedPartner(_ p: PersonState) async {
        var p = p
        let model = AppModel.shared
        if !p.name.isEmpty { UserDefaults.standard.set(p.name, forKey: "partnerName") }
        if !p.pronouns.isEmpty { UserDefaults.standard.set(p.pronouns, forKey: "partnerPronouns") }
        if let snap = p.snap {
            let local = "snaps/partner.jpg"
            if snap.at != model.partner.snap?.at, snap.at != fetchingSnap, let pairId, let partnerUid {
                fetchingSnap = snap.at; defer { fetchingSnap = nil }
                let url = SnapFiles.url(local)
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: url)   // never show the old photo with the new caption
                // The new snap's time can arrive before its upload finishes; keep trying for ~30 s.
                for _ in 0..<10 where !FileManager.default.fileExists(atPath: url.path) {
                    await Self.download("pairs/\(pairId)/snaps/\(partnerUid).jpg", to: url)
                    if !FileManager.default.fileExists(atPath: url.path) { try? await Task.sleep(for: .seconds(3)) }
                }
            }
            p.snap?.imageFile = local
        }
        if p.trip != model.partner.trip { RideActivity.partner(p.trip, name: Person.me.partner.name) }
        if p != model.partner { model.partner = p }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func received(_ msgs: [Message]) async {
        let model = AppModel.shared
        for m in msgs where m.file != nil && !FileManager.default.fileExists(atPath: SnapFiles.url(m.file!).path) {
            guard let pairId else { continue }
            let url = SnapFiles.url(m.file!)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            await Self.download("pairs/\(pairId)/media/\(url.lastPathComponent)", to: url)
        }
        // Local-only lines (e.g. "You sent a snap") stay; everything else comes from the server.
        let local = model.messages.filter { $0.kind == .line && !msgs.map(\.id).contains($0.id) }
        model.messages = (msgs + local).sorted { $0.at < $1.at }
    }

    private func remotelyUnpaired() {
        listeners.forEach { $0.remove() }
        listeners = []
        partnerListening = false
        pairId = nil
        UserDefaults.standard.removeObject(forKey: "pairId")
        AppModel.shared.partner = PersonState()
        UserDefaults.standard.set(false, forKey: "setupDone")
    }

    // MARK: SyncBackend

    /// What was last uploaded. Every received update re-runs save(); without this each phone re-uploaded its
    /// unchanged state on every echo, the other phone's listener fired, and writes queued for over a minute.
    private var lastPushed: (me: PersonState, pair: PairState, events: [Event])?

    func push(me: PersonState, pair: PairState, events: [Event]) {
        guard let pairId, let uid else { return log.info("push skipped: not paired or signed in yet") }
        let l = lastPushed
        if let l, l.me == me, l.pair == pair, l.events == events { return }
        lastPushed = (me, pair, events)
        let base = db.document("pairs/\(pairId)")
        // Only what changed goes out.
        if l?.me != me {
            try? base.collection("people").document(uid).setData(from: me) { e in
                if let e { log.error("people write failed: \(e.localizedDescription, privacy: .public)") }
            }
        }
        if l?.pair != pair { base.setData(["pair": (try? Firestore.Encoder().encode(pair)) ?? [:]], merge: true, completion: logged("pair write")) }
        if l?.events != events {
            base.collection("events").document(uid).setData(["list": events.compactMap { try? Firestore.Encoder().encode($0) }], completion: logged("events write"))
        }
        if let snap = me.snap, snap.imageFile == "snaps/mine.jpg", snap.at > (lastSnapUpload ?? .distantPast) {
            lastSnapUpload = snap.at
            let path = "pairs/\(pairId)/snaps/\(uid).jpg", file = SnapFiles.url(snap.imageFile)
            Task { await Self.upload(file, to: path) }
        }
    }
    private var lastSnapUpload: Date?

    func send(_ o: Outbound) {
        guard let pairId, let uid else { return }
        let (kind, text): (String, String) = switch o {
        case .heart: ("heart", "")
        case .tap(let t): ("tap", t)
        case .ask: ("ask", "")
        case .home: ("home", "")
        case .up: ("up", "")
        case .snap: ("snap", AppModel.shared.me.snap?.caption ?? "")
        case .message: ("message", "")
        case .callRequest(let t): ("call", t)
        case .callAnswer(let yes): ("answer", yes ? "accepted" : "declined")
        case .answered: ("answered", "")
        case .memory: ("memory", "")
        case .thought: ("thought", "")
        case .reacted(let e): ("reacted", e)
        case .hold: ("hold", "")
        case .checkIn(let t): ("checkin", t)
        case .spot(let t): ("spot", t)
        case .quiz(let t): ("quiz", t)
        case .game(let t): ("game", t)
        case .other(let k, let t): (k, t)
        }
        let ref = db.collection("pairs/\(pairId)/moments").document()
        ref.setData(["uid": uid, "name": UserDefaults.standard.string(forKey: "myName") ?? "", "person": Person.me.rawValue,
                     "kind": kind, "text": text, "at": FieldValue.serverTimestamp()], completion: logged("moment \(kind)"))
        lastMoment = ref
    }

    /// Undo: deletes the last moment. "Home" waits 30 s on the server, so undoing it in time means no push at all.
    func unsend() { lastMoment?.delete(); lastMoment = nil }

    func sendMessage(_ m: Message) {
        guard let pairId, let uid else { return log.error("message not sent: pairId \(self.pairId ?? "nil", privacy: .public) uid \(self.uid ?? "nil", privacy: .public)") }
        Task {
            if let file = m.file {
                await Self.upload(SnapFiles.url(file), to: "pairs/\(pairId)/media/\(SnapFiles.url(file).lastPathComponent)")
            }
            var data = (try? Firestore.Encoder().encode(m)) ?? [:]
            data["uid"] = uid
            data["name"] = UserDefaults.standard.string(forKey: "myName") ?? ""
            do { try await db.document("pairs/\(pairId)/messages/\(m.id.uuidString)").setData(data) }
            catch {
                log.error("message write failed: \(error.localizedDescription, privacy: .public)")
                await MainActor.run { AppModel.shared.show("Couldn’t send that message") }
            }
            if m.kind != .tap && m.kind != .line { send(.message) }
        }
    }

    /// Dotted path so both phones can react at once; an old build-7 ❤️ of mine goes at the same time.
    func react(_ id: UUID, by who: Person, _ emoji: String?) {
        guard let pairId else { return }
        db.document("pairs/\(pairId)/messages/\(id.uuidString)")
            .updateData(["reacts.\(who.rawValue)": emoji ?? FieldValue.delete(), "hearts": FieldValue.arrayRemove([who.rawValue])],
                        completion: logged("reaction"))
    }

    func pin(_ id: UUID, _ on: Bool) {
        guard let pairId else { return }
        db.document("pairs/\(pairId)/messages/\(id.uuidString)").updateData(["pinned": on ? true : FieldValue.delete()], completion: logged("pin"))
    }

    /// Only the named fields, from either phone (e.g. a note's openedAt, a journal entry's hearts). nil deletes the field.
    func update(_ collection: String, id: UUID, _ fields: [String: Any?]) {
        guard let pairId else { return }
        db.document("pairs/\(pairId)/\(collection)/\(id.uuidString)")
            .updateData(fields.mapValues { $0 ?? FieldValue.delete() }, completion: logged("\(collection) update"))
    }

    /// Widget buttons run in a background launch: wait until signed in and paired, and for writes to reach the server.
    func ready() async -> Bool {
        for _ in 0..<50 where uid == nil || pairId == nil { try? await Task.sleep(for: .milliseconds(200)) }
        return uid != nil && pairId != nil
    }
    func flush() async { try? await db.waitForPendingWrites() }

    // MARK: Pet: one document, changed in a transaction so two phones caring at once both count

    /// Runs `act` on the server's copy. Returns the refusal (e.g. "asleep"), or nil when it went through.
    func pet(_ id: UUID, _ act: @escaping @Sendable (inout Pet) -> String?) async -> String? {
        guard let pairId else { return "Not paired yet" }
        let path = "pairs/\(pairId)/pets/\(id.uuidString)"
        do {
            return try await Self.transact { txn -> String? in
                let ref = Firestore.firestore().document(path)
                var p = try txn.getDocument(ref).data(as: Pet.self)
                if let no = act(&p) { return no }
                try txn.setData(from: p, forDocument: ref)
                return nil
            }
        } catch {
            log.error("pet update failed: \(error.localizedDescription, privacy: .public)")
            return "Couldn’t reach \(AppModel.shared.pets.first { $0.id == id }?.name ?? "your pet"). Check your connection."
        }
    }

    /// Adopting: a new document per pet.
    func adopt(_ p: Pet) async -> Bool {
        guard let pairId else { return false }
        let path = "pairs/\(pairId)/pets/\(p.id.uuidString)"
        do {
            return try await Self.transact { txn -> Bool in
                let ref = Firestore.firestore().document(path)
                if try txn.getDocument(ref).exists { return false }
                try txn.setData(from: p, forDocument: ref)
                return true
            }
        } catch { log.error("adopt failed: \(error.localizedDescription, privacy: .public)"); return false }
    }

    private final class Box<T>: @unchecked Sendable { let value: T; init(_ v: T) { value = v } }

    /// Firestore's transaction API, as async/await that Swift 6 accepts.
    nonisolated private static func transact<T: Sendable>(_ body: @escaping @Sendable (Transaction) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<T, Error>) in
            Firestore.firestore().runTransaction({ txn, errorPointer -> Any? in
                do { return Box(try body(txn)) } catch { errorPointer?.pointee = error as NSError; return nil }
            }, completion: { result, error in
                if let error { k.resume(throwing: error) }
                else if let b = result as? Box<T> { k.resume(returning: b.value) }
                else { k.resume(throwing: URLError(.unknown)) }
            })
        }
    }

    func markRead(_ ids: [UUID]) {
        guard let pairId else { return }
        for id in ids { db.document("pairs/\(pairId)/messages/\(id.uuidString)").updateData(["readAt": Timestamp(date: .now)], completion: logged("read receipt")) }
    }

    // MARK: Together: answers, memories

    func answer(_ day: String, _ text: String, notify: Outbound = .answered) async {
        guard let pairId, let uid else { return }
        do { try await db.document("pairs/\(pairId)/answers/\(day)_\(uid)").setData(["uid": uid, "date": day, "text": text]) }
        catch { log.error("answer write failed: \(error.localizedDescription, privacy: .public)") }
        send(notify)
    }

    /// Readable only once my own answer exists (server rule), so this returns nil until then.
    func partnerAnswer(_ day: String) async -> String? {
        guard let pairId, let partnerUid else { return nil }
        return try? await db.document("pairs/\(pairId)/answers/\(day)_\(partnerUid)").getDocument().get("text") as? String
    }

    /// New thoughts carry the owner's uid; moves and reactions from either phone replace only the fields.
    func saveThought(_ t: Thought, new: Bool) {
        guard let pairId, let uid, var data = try? Firestore.Encoder().encode(t) else { return }
        let ref = db.document("pairs/\(pairId)/board/\(t.id.uuidString)")
        if new { data["uid"] = uid; ref.setData(data, completion: logged("\(ref.path) write")) } else { ref.updateData(data, completion: logged("\(ref.path) update")) }
    }

    func deleteThought(_ id: UUID) {
        guard let pairId else { return }
        db.document("pairs/\(pairId)/board/\(id.uuidString)").delete(completion: logged("thought delete"))
    }

    /// Shared items either of you can edit: new ones carry the owner's uid, edits replace only the fields.
    func save<T: Encodable>(_ collection: String, _ value: T, id: UUID, new: Bool) {
        guard let pairId, let uid, var data = try? Firestore.Encoder().encode(value) else { return }
        let ref = db.document("pairs/\(pairId)/\(collection)/\(id.uuidString)")
        if new { data["uid"] = uid; ref.setData(data, completion: logged("\(ref.path) write")) } else { ref.updateData(data, completion: logged("\(ref.path) update")) }
    }

    func remove(_ collection: String, id: UUID) {
        guard let pairId else { return }
        db.document("pairs/\(pairId)/\(collection)/\(id.uuidString)").delete(completion: logged("\(collection) delete"))
    }

    func addMemory(_ m: Memory) {
        guard let pairId, let uid else { return }
        Task {
            if let f = m.file { await Self.upload(SnapFiles.url(f), to: "pairs/\(pairId)/memories/\(SnapFiles.url(f).lastPathComponent)") }
            var data = (try? Firestore.Encoder().encode(m)) ?? [:]
            data["uid"] = uid
            do { try await db.document("pairs/\(pairId)/memories/\(m.id.uuidString)").setData(data) }
            catch { log.error("memory write failed: \(error.localizedDescription, privacy: .public)") }
            send(.memory)
        }
    }

    nonisolated private static func download(_ path: String, to url: URL) async {
        do { _ = try await Storage.storage().reference(withPath: path).writeAsync(toFile: url) }
        catch { log.error("download \(path, privacy: .public) failed: \(error.localizedDescription, privacy: .public)") }
    }

    nonisolated private static func upload(_ file: URL, to path: String) async {
        do { _ = try await Storage.storage().reference(withPath: path).putFileAsync(from: file) }
        catch { log.error("upload \(path, privacy: .public) failed: \(error.localizedDescription, privacy: .public)") }
    }

    func unpair() {
        guard let pairId else { return }
        db.document("pairs/\(pairId)").delete()   // a Cloud Function removes the rest for both phones
        remotelyUnpaired()
    }
}
