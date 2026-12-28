import SwiftUI
import PhotosUI
import AVKit
import UniformTypeIdentifiers

/// C1 thread, C2 voice recording, C3 photos & videos.
struct ChatScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var text = ""
    @State private var attach = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var showSelfie = false
    @State private var showSnap = false
    @StateObject private var recorder = VoiceRecorder()
    @State private var replying: Message?
    @State private var ideas = false
    @State private var noFaceTime = false
    @State private var visible = false
    @State private var searching = false
    @State private var query = ""
    @State private var jump: UUID?
    @State private var flash: UUID?
    @State private var showPins = false
    @State private var callTopic: CallTopic?
    @State private var viewing: MediaItem?
    @FocusState private var typing: Bool
    @FocusState private var searchFocus: Bool
    static let emojis = ["❤️", "😂", "😮", "😢", "👍", "🔥", "🙏"]

    var body: some View {
        let partner = model.who.partner
        VStack(spacing: 0) {
            header(partner)
            pinnedBar
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(days, id: \.0) { day, msgs in
                            Text(day).font(.footnote.weight(.semibold)).foregroundColor(.usInk2).padding(.vertical, 8)
                            ForEach(msgs) { row($0, proxy).id($0.id) }
                        }
                        if let last = model.messages.last(where: { $0.from == model.who }), let read = last.readAt {
                            Text("Read \(Overlap.hhmm(read, model.me.timeZone))").font(.caption).foregroundColor(.usInk3)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.horizontal, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .simultaneousGesture(TapGesture().onEnded { typing = false })   // tap the conversation to put the keyboard away
                .overlay { if searching && !query.trimmingCharacters(in: .whitespaces).isEmpty { results } }
                .onAppear {
                    proxy.scrollTo("end")
                    visible = true
                    model.markRead()
                }
                .onDisappear { visible = false }
                .onChange(of: model.messages.count) { _ in
                    withAnimation { proxy.scrollTo("end") }
                    if visible && phase == .active { model.markRead() }
                }
                .onChange(of: phase) { p in if p == .active && visible { model.markRead() } }
                // The keyboard shrinks the thread; keep the newest message in view, like WhatsApp.
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                    if typing { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("end", anchor: .bottom) } }
                }
                .onChange(of: jump) { id in
                    guard let id else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                    withAnimation(.easeIn(duration: 0.2)) { flash = id }
                    jump = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation(.easeOut(duration: 0.5)) { if flash == id { flash = nil } } }
                }
            }
            composer
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .confirmationDialog("Send to \(partner.name)", isPresented: $attach, titleVisibility: .visible) {
            Button("Video message · a quick selfie video") { recordSelfie() }
            Button("Camera · photo or video, up to 2 minutes") {
                #if targetEnvironment(simulator)
                // ponytail: no camera here; sends a test photo and a test video so the viewer can be tested
                if let p = FakeVideo.photo() { sendFile(p, kind: .photo) }
                Task { if let v = await FakeVideo.make() { sendFile(v, kind: .video) } }
                #else
                showCamera = true
                #endif
            }
            Button("Photos & videos · from your library") { showLibrary = true }
            Button("Snap to \(partner.their) widget · shows on \(partner.their) home screen") { showSnap = true }
        }
        .photosPicker(isPresented: $showLibrary, selection: $pickerItem, matching: .any(of: [.images, .videos]))
        .onChange(of: pickerItem) { item in if let item { Task { await sendPicked(item) } } }
        .fullScreenCover(isPresented: $showCamera) { CameraCapture { url, isVideo in sendFile(url, kind: isVideo ? .video : .photo) }.ignoresSafeArea() }
        .fullScreenCover(isPresented: $showSelfie) { CameraCapture(selfie: true) { url, _ in sendFile(url, kind: .video, round: true) }.ignoresSafeArea() }
        .fullScreenCover(isPresented: $showSnap) { SnapCamera() }
        .fullScreenCover(item: $viewing) { MediaViewer(items: media, start: $0.id) }
        .alert("Can’t call yet", isPresented: $noFaceTime) { Button("OK", role: .cancel) {} } message: { Text(model.noFaceTimeText) }
        .sheet(isPresented: $ideas) { ChatIdeasSheet { text = $0; typing = true } }
        .sheet(isPresented: $showPins) { PinsSheet { jump = $0 } }
        .sheet(item: $callTopic) { t in
            CallTimeSheet(title: "Talk on a call", subject: t.message?.preview) { when in talkOnCall(about: t.message, at: when) }
        }
    }

    private func header(_ partner: Person) -> some View {
        HStack(spacing: 10) {
            if searching {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.usInk2)
                    TextField("Search messages", text: $query).focused($searchFocus).submitLabel(.search)
                }
                .padding(.horizontal, 12).frame(height: 36)
                .background(Color.usFill, in: Capsule())
                Button("Cancel") { searching = false; query = "" }.foregroundColor(.usTint)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(partner.name).font(.title3.weight(.semibold))
                    Text("\(Overlap.hhmm(.now, model.partner.timeZone)) in \(model.partner.city)\(model.partner.status.map { " · \($0.text)" } ?? "")")
                        .font(.subheadline).foregroundColor(.usInk2)
                }
                Spacer()
                Button { searching = true; searchFocus = true } label: {
                    Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).frame(width: 36, height: 36)
                        .background(Color.usFill, in: Circle())
                }
                .accessibilityLabel("Search messages")
                Button { noFaceTime = !model.callPartner() } label: {
                    Label("Call", systemImage: "video").font(.subheadline.weight(.semibold)).foregroundColor(model.who.ink)
                        .padding(.horizontal, 14).frame(height: 36).background(model.who.soft, in: Capsule())
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .overlay(alignment: .bottom) { Hairline() }
    }

    @ViewBuilder private var pinnedBar: some View {
        let pins = model.messages.filter { $0.pinned == true }
        if let last = pins.last, !searching {
            Button { if pins.count == 1 { jump = last.id } else { showPins = true } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "pin.fill").foregroundColor(.usTint).rotationEffect(.degrees(45))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pins.count > 1 ? "\(pins.count) pinned" : "Pinned").font(.caption.weight(.semibold)).foregroundColor(.usTint)
                        Text(last.preview).font(.subheadline).lineLimit(1).foregroundColor(.usInk)
                    }
                    Spacer()
                    if pins.count > 1 { Image(systemName: "chevron.right").font(.caption).foregroundColor(.usInk3) }
                }
                .padding(.horizontal, 20).padding(.vertical, 8)
                .background(Color.usSurface2)
            }
            .accessibilityLabel("Pinned messages")
            .overlay(alignment: .bottom) { Hairline() }
        }
    }

    /// Newest first; only the messages on this phone (the last few hundred).
    private var results: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        let hits = model.messages.filter { ($0.kind == .text || $0.kind == .tap) && $0.text.localizedCaseInsensitiveContains(q) }.reversed()
        return List {
            if hits.isEmpty { Text("No messages with “\(q)”").foregroundColor(.usInk2) }
            ForEach(Array(hits)) { m in
                Button { searching = false; query = ""; typing = false; searchFocus = false; jump = m.id } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(m.from == model.who ? "You" : m.from.name).font(.caption.weight(.semibold)).foregroundColor(m.from.ink)
                            Spacer()
                            Text(m.at.formatted(.dateTime.day().month().hour().minute())).font(.caption).foregroundColor(.usInk3)
                        }
                        Text(m.text).lineLimit(3).foregroundColor(.usInk)
                    }
                }
                .accessibilityLabel("Result: \(m.text)")
            }
        }
        .listStyle(.plain)
        .background(Color.usBg)
    }

    private var days: [(String, [Message])] {
        let groups = Dictionary(grouping: model.messages) { Calendar.current.startOfDay(for: $0.at) }
        return groups.keys.sorted().map { d in
            (Calendar.current.isDateInToday(d) ? "Today" : Calendar.current.isDateInYesterday(d) ? "Yesterday" : d.formatted(.dateTime.weekday(.wide).day().month()),
             groups[d]!)
        }
    }

    @ViewBuilder private func row(_ m: Message, _ proxy: ScrollViewProxy) -> some View {
        let mine = m.from == model.who
        switch m.kind {
        case .tap, .line:
            Text(m.kind == .line ? m.text : "\(mine ? "You" : m.from.name) · \(m.text) · \(Overlap.hhmm(m.at, model.me.timeZone))")
                .font(.footnote).foregroundColor(.usInk2).frame(maxWidth: .infinity)
        default:
            let reactions = m.reactions
            SwipeRow(time: m.at.formatted(date: .omitted, time: .shortened), onReply: { reply(to: m) }) { HStack {
                if mine { Spacer(minLength: 60) }
                VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                    if m.pinned == true {
                        Label("Pinned", systemImage: "pin.fill").font(.caption2.weight(.semibold)).foregroundColor(.usInk3)
                    }
                    if let id = m.replyTo {
                        let original = model.messages.first { $0.id == id }
                        Button { jump = id } label: {
                            quote(original.map { $0.from == model.who ? "You" : $0.from.name } ?? "Reply",
                                  original?.preview ?? "Original message")
                        }
                        .buttonStyle(.plain)
                    }
                    bubble(m, mine: mine)
                        .overlay(alignment: mine ? .bottomLeading : .bottomTrailing) {
                            if !reactions.isEmpty { reactionBadge(reactions).offset(x: mine ? -8 : 8, y: 12) }
                        }
                        .padding(.bottom, reactions.isEmpty ? 0 : 10)
                        .onTapGesture(count: 2) { react(m, "❤️") }
                }
                .contextMenu { menu(m) }
                if !mine { Spacer(minLength: 60) }
            } }
            .background(RoundedRectangle(cornerRadius: 12).fill(flash == m.id ? Color.usTint.opacity(0.15) : .clear).padding(-4))
        }
    }

    private func reactionBadge(_ r: [String: String]) -> some View {
        let unique = Array(Set(r.values)).sorted()
        let label = r.values.allSatisfy { $0 == "❤️" } ? (r.count > 1 ? "Loved by both" : "Loved") : "Reactions \(r.values.sorted().joined(separator: " "))"
        return Text(unique.joined() + (unique.count == 1 && r.count > 1 ? " 2" : "")).font(.caption2)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Color.usBg, in: Capsule()).overlay(Capsule().stroke(Color.usFill))
            .transition(.scale.combined(with: .opacity))
            .accessibilityLabel(label)
    }

    @ViewBuilder private func menu(_ m: Message) -> some View {
        let mineR = m.reactions[model.who.rawValue]
        if #available(iOS 17, *) {
            ControlGroup {
                ForEach(Self.emojis, id: \.self) { e in Button { react(m, e) } label: { Text(mineR == e ? "\(e)✓" : e) } }
            }
            .controlGroupStyle(.palette)
            .menuActionDismissBehavior(.enabled)   // picking a reaction closes the menu, like WhatsApp
        } else {
            Menu { ForEach(Self.emojis, id: \.self) { e in Button(mineR == e ? "\(e) ✓" : e) { react(m, e) } } } label: { Label("React", systemImage: "face.smiling") }
        }
        Button { reply(to: m) } label: { Label("Reply", systemImage: "arrowshape.turn.up.left") }
        Button { model.pin(m.id, m.pinned != true) } label: { Label(m.pinned == true ? "Unpin" : "Pin", systemImage: m.pinned == true ? "pin.slash" : "pin") }
        Button { callTopic = CallTopic(message: m) } label: { Label("Talk about this on a call", systemImage: "video") }
        if m.kind == .text { Button { UIPasteboard.general.string = m.text } label: { Label("Copy", systemImage: "doc.on.doc") } }
    }

    /// The same emoji again takes it back; a new one replaces mine.
    private func react(_ m: Message, _ e: String) {
        let on = m.reactions[model.who.rawValue] != e
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { model.react(m.id, on ? e : nil) }
        if on { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    }

    private func reply(to m: Message) {
        replying = m
        typing = true
    }

    /// Now: FaceTime and say so. Later: a call request in the calendar, and a message pointing at the topic.
    private func talkOnCall(about m: Message?, at when: Date?) {
        var msg = Message(from: model.who, kind: .text, text: "")
        msg.replyTo = m?.id
        if let when {
            let subject = m.map { String($0.preview.prefix(40)) }
            model.requestCall(Event(owner: model.who, title: subject.map { "Talk: \($0)" } ?? "Talk on a call", start: when,
                                    end: when.addingTimeInterval(1800), kind: .call, shared: true, request: true))
            msg.text = "📞 Let’s talk about this on a call · \(when.formatted(.dateTime.weekday().hour().minute()))"
        } else {
            if !model.callPartner() { noFaceTime = true; return }
            msg.text = "📞 Calling you about this"
        }
        model.sendMessage(msg)
    }

    private func quote(_ name: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(model.who.ink).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.caption.weight(.semibold)).foregroundColor(model.who.ink)
                Text(text).font(.caption).foregroundColor(.usInk2).lineLimit(1)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.usFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// Sends and clears any reply in progress.
    private func send(_ m: Message) {
        var m = m
        m.replyTo = replying?.id
        replying = nil
        model.sendMessage(m)
    }

    /// Every photo and video in the thread, oldest first, for swiping through full screen.
    private var media: [MediaItem] {
        model.messages.compactMap { m in
            guard m.round != true, m.kind == .photo || m.kind == .video, let f = m.file else { return nil }
            return MediaItem(id: m.id, url: SnapFiles.url(f), video: m.kind == .video)
        }
    }

    @ViewBuilder private func bubble(_ m: Message, mine: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        switch m.kind {
        case .voice:
            VoiceBubble(url: SnapFiles.url(m.file ?? ""), seconds: m.seconds ?? 0, tint: mine ? model.who.ink : .usInk)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(mine ? model.who.soft : Color.usSurface, in: shape)
        case .photo:
            if let img = UIImage(contentsOfFile: SnapFiles.url(m.file ?? "").path) {
                Image(uiImage: img).resizable().scaledToFill().frame(width: 220, height: 260).clipShape(shape)
                    .contentShape(shape)
                    .onTapGesture { viewing = MediaItem(id: m.id, url: SnapFiles.url(m.file ?? ""), video: false) }
                    .accessibilityElement().accessibilityLabel("Photo").accessibilityAddTraits(.isButton)
                    .accessibilityAction { viewing = MediaItem(id: m.id, url: SnapFiles.url(m.file ?? ""), video: false) }
            }
        case .video where m.round == true:
            RoundVideo(url: SnapFiles.url(m.file ?? ""), tint: m.from.color)
        case .video:
            VideoThumb(url: SnapFiles.url(m.file ?? "")).frame(width: 220, height: 260).clipShape(shape)
                .contentShape(shape)
                .onTapGesture { viewing = MediaItem(id: m.id, url: SnapFiles.url(m.file ?? ""), video: true) }
                .accessibilityElement().accessibilityLabel("Video").accessibilityAddTraits(.isButton)
                .accessibilityAction { viewing = MediaItem(id: m.id, url: SnapFiles.url(m.file ?? ""), video: true) }
        default:
            Text(m.text).padding(.horizontal, 14).padding(.vertical, 10)
                .foregroundColor(mine ? model.who.ink : .usInk)
                .background(mine ? model.who.soft : Color.usSurface, in: shape)
        }
    }

    // MARK: Composer

    private var composer: some View {
        VStack(spacing: 8) {
            if recorder.recording {
                HStack {
                    Text("Let go to send · slide left to cancel").font(.footnote).foregroundColor(.usInk2)
                    Spacer()
                    Text(String(format: "%d:%02d", recorder.elapsed / 60, recorder.elapsed % 60)).font(.body.monospacedDigit().weight(.semibold))
                        .foregroundColor(.usCancel)
                }
                .padding(.horizontal, 20)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button { ideas = true } label: { Text("💡 Ideas").chip() }
                        Button { callTopic = CallTopic(message: model.messages.last { $0.from != model.who && $0.kind == .text }) } label: {
                            Text("📞 Talk on a call").chip()
                        }
                        ForEach(["Missing you", model.who == .partnerA ? "Box box?" : "Call later?", "Nox, goodnight"], id: \.self) { t in
                            Button { send(Message(from: model.who, kind: .text, text: t)) } label: { Text(t).chip() }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            if let r = replying {
                HStack {
                    quote("Replying to \(r.from == model.who ? "yourself" : r.from.name)", r.preview)
                    Spacer()
                    Button { replying = nil } label: { Image(systemName: "xmark").foregroundColor(.usInk2).frame(width: 32, height: 32) }
                        .accessibilityLabel("Cancel reply")
                }
                .padding(.horizontal, 16)
            }
            HStack(spacing: 10) {
                Button { attach = true } label: {
                    Image(systemName: "camera").frame(width: 40, height: 40).background(Color.usFill, in: Circle())
                }
                .accessibilityLabel("Attach")
                TextField("Message", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($typing)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color.usSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                if text.trimmingCharacters(in: .whitespaces).isEmpty {
                    Image(systemName: "mic").font(.system(size: 18, weight: .semibold))
                        .foregroundColor(recorder.recording ? .usOnTint : .usInk)
                        .frame(width: 40, height: 40)
                        .background(recorder.recording ? Color.usTint : Color.usFill, in: Circle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { v in if !recorder.recording { recorder.start() }; recorder.cancelled = v.translation.width < -80 }
                            .onEnded { _ in if let (file, secs) = recorder.stop() { send(Message(from: model.who, kind: .voice, file: file, seconds: secs)) } })
                } else {
                    Button {
                        send(Message(from: model.who, kind: .text, text: text.trimmingCharacters(in: .whitespacesAndNewlines)))
                        text = ""
                    } label: {
                        Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold)).foregroundColor(.usOnTint)
                            .frame(width: 40, height: 40).background(Color.usTint, in: Circle())
                    }
                    .accessibilityLabel("Send")
                }
            }
            .foregroundColor(.usInk)
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
        .padding(.top, 8)
        .background(Color.usBg)
    }

    private func recordSelfie() {
        #if targetEnvironment(simulator)
        Task { if let url = await FakeVideo.make() { sendFile(url, kind: .video, round: true) } }   // no camera here; a short test clip instead
        #else
        showSelfie = true
        #endif
    }

    private func sendPicked(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }), let movie = try? await item.loadTransferable(type: Movie.self) {
            sendFile(movie.url, kind: .video)
        } else if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
                  let jpg = img.jpegData(compressionQuality: 0.8) {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
            try? jpg.write(to: tmp)
            sendFile(tmp, kind: .photo)
        }
    }

    private func sendFile(_ url: URL, kind: Message.Kind, round: Bool = false) {
        let name = "chat/\(UUID().uuidString).\(url.pathExtension.isEmpty ? (kind == .video ? "mov" : "jpg") : url.pathExtension)"
        let dest = SnapFiles.url(name)
        try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: url, to: dest)
        var m = Message(from: model.who, kind: kind, file: name)
        if round { m.round = true }
        send(m)
    }
}

struct CallTopic: Identifiable { let id = UUID(); let message: Message? }

struct Movie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return Movie(url: copy)
        }
    }
}

// MARK: Voice

@MainActor final class VoiceRecorder: ObservableObject {
    @Published var recording = false
    @Published var elapsed = 0
    var cancelled = false
    private var recorder: AVAudioRecorder?
    private var file = ""
    private var timer: Timer?

    func start() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try? session.setActive(true)
        file = "chat/\(UUID().uuidString).m4a"
        let url = SnapFiles.url(file)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        recorder = try? AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22050, AVNumberOfChannelsKey: 1])
        recorder?.record()
        recording = true
        cancelled = false
        elapsed = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.elapsed += 1 } }
    }

    /// Returns the file and length, or nil if cancelled or too short.
    func stop() -> (String, Int)? {
        let secs = Int(recorder?.currentTime ?? 0)
        recorder?.stop()
        timer?.invalidate()
        recording = false
        if cancelled || secs < 1 { try? FileManager.default.removeItem(at: SnapFiles.url(file)); return nil }
        return (file, secs)
    }
}

struct VoiceBubble: View {
    let url: URL
    let seconds: Int
    let tint: Color
    @State private var player: AVAudioPlayer?

    var body: some View {
        HStack(spacing: 10) {
            Button { play() } label: { Image(systemName: player?.isPlaying == true ? "pause.fill" : "play.fill") }
            HStack(spacing: 2) {
                ForEach(0..<22, id: \.self) { i in
                    Capsule().frame(width: 3, height: CGFloat(6 + (i * 7 % 13)))
                }
            }
            .opacity(0.6)
            Text(String(format: "%d:%02d", seconds / 60, seconds % 60)).font(.footnote.monospacedDigit())
        }
        .foregroundColor(tint)
    }

    private func play() {
        if player?.isPlaying == true { player?.pause(); return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}

// MARK: Camera for chat (photo or video, up to 2 minutes)

struct CameraCapture: UIViewControllerRepresentable {
    var selfie = false               // video message: front camera, video only, up to a minute
    let done: (URL, Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.mediaTypes = selfie ? [UTType.movie.identifier] : [UTType.image.identifier, UTType.movie.identifier]
        p.videoMaximumDuration = selfie ? 60 : 120
        if selfie, p.sourceType == .camera {
            p.cameraDevice = .front
            p.videoQuality = .typeMedium   // small enough to send quickly
        }
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraCapture
        init(_ p: CameraCapture) { parent = p }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let url = info[.mediaURL] as? URL {
                parent.done(url, true)
            } else if let img = info[.originalImage] as? UIImage, let data = img.jpegData(compressionQuality: 0.8) {
                let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
                try? data.write(to: tmp)
                parent.done(tmp, false)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// Drag right: the bubble follows, a reply arrow fades in, release past the tick to reply.
/// Drag left: the bubble slides over to show when it was sent. Mostly-vertical drags are left to the scroll.
struct SwipeRow<Content: View>: View {
    let time: String
    let onReply: () -> Void
    @ViewBuilder let content: Content
    @State private var dx: CGFloat = 0
    @State private var armed = false

    var body: some View {
        content
            .offset(x: dx)
            .background(alignment: .leading) {
                Image(systemName: "arrowshape.turn.up.left.fill").font(.footnote).foregroundColor(.usInk2)
                    .frame(width: 30, height: 30).background(Color.usFill, in: Circle())
                    .scaleEffect(armed ? 1.1 : 0.6 + 0.4 * min(max(dx, 0), 60) / 60)
                    .opacity(Double(min(max(dx, 0), 60) / 60))
            }
            .background(alignment: .trailing) {
                Text(time).font(.caption2.monospacedDigit()).foregroundColor(.usInk2)
                    .opacity(Double(min(max(-dx, 0), 50) / 50))
            }
            .simultaneousGesture(DragGesture(minimumDistance: 15)
                .onChanged { v in
                    guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                    let w = v.translation.width
                    dx = w > 0 ? min(w * 0.7, 80) : max(w * 0.7, -64)   // a little resistance, capped
                    if (dx > 56) != armed {
                        armed = dx > 56
                        if armed { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    }
                }
                .onEnded { _ in
                    if armed { onReply() }
                    armed = false
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { dx = 0 }
                })
    }
}
