import SwiftUI
import AVFoundation
import AVKit

/// Every pinned message; tap one to jump to it, swipe to unpin.
struct PinsSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let jump: (UUID) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.messages.filter { $0.pinned == true }.reversed()) { m in
                    Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { jump(m.id) } } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(m.from == model.who ? "You" : m.from.name) · \(m.at.formatted(.dateTime.day().month()))")
                                .font(.caption.weight(.semibold)).foregroundColor(m.from.ink)
                            Text(m.preview).foregroundColor(.usInk).lineLimit(3)
                        }
                    }
                    .swipeActions { Button("Unpin") { model.pin(m.id, false) }.tint(.usTint) }
                }
            }
            .navigationTitle("Pinned").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
        .tint(.usTint)
    }
}

/// When to call: now, the next time you're both free, or a time you pick. nil = now.
struct CallTimeSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let title: String
    let subject: String?
    var allowNow = true
    let done: (Date?) -> Void
    @State private var picked = Calendar.current.date(byAdding: .hour, value: 1, to: .now)!

    var body: some View {
        let free = Overlap.next(me: model.me, partner: model.partner, events: model.events, from: .now.addingTimeInterval(600))
        NavigationStack {
            Form {
                if let subject { Section("About") { Text(subject).foregroundColor(.usInk2).lineLimit(3) } }
                Section {
                    if allowNow { Button { finish(nil) } label: { Label("Call now", systemImage: "video.fill") } }
                    if let free {
                        Button { finish(free.start) } label: {
                            Label("When you’re both free · \(free.start.formatted(.dateTime.weekday().hour().minute()))", systemImage: "sparkles")
                        }
                    }
                }
                Section("Or pick a time") {
                    DatePicker("Time", selection: $picked, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                    Button("Ask \(model.who.partner.name) for this time") { finish(picked) }
                }
                Section { Text("A later time goes into both calendars as a call request \(model.who.partner.name) can accept.").font(.footnote).foregroundColor(.usInk2) }
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.large])   // the "ask for this time" button must never hide below a half sheet
        .tint(.usTint)
    }

    private func finish(_ d: Date?) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { done(d) } }
}

/// A video message: a circle with the first frame; tap to play with sound, tap again to pause.
struct RoundVideo: View {
    let url: URL
    let tint: Color
    @State private var player: AVPlayer?
    @State private var playing = false
    @State private var seconds = 0

    var body: some View {
        ZStack {
            Circle().fill(Color.usFill)
            if let player { PlayerLayer(player: player).clipShape(Circle()) } else { ProgressView() }
            if !playing {
                Image(systemName: "play.fill").font(.system(size: 26, weight: .bold)).foregroundColor(.white)
                    .frame(width: 56, height: 56).background(.black.opacity(0.35), in: Circle())
                if seconds > 0 {
                    Text(String(format: "%d:%02d", seconds / 60, seconds % 60)).font(.caption.monospacedDigit().weight(.semibold)).foregroundColor(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(.black.opacity(0.4), in: Capsule())
                        .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 14)
                }
            }
        }
        .frame(width: 200, height: 200)
        .overlay(Circle().stroke(tint, lineWidth: 3))
        .contentShape(Circle())
        .onTapGesture { toggle() }
        .task {
            // The other phone may still be downloading it.
            while !FileManager.default.fileExists(atPath: url.path) { try? await Task.sleep(for: .seconds(1)) }
            let p = AVPlayer(url: url)
            player = p
            if let d = try? await p.currentItem?.asset.load(.duration) { seconds = max(1, Int(d.seconds.rounded())) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { n in
            guard let item = n.object as? AVPlayerItem, item === player?.currentItem else { return }
            playing = false
            player?.seek(to: .zero)
        }
        .onDisappear { player?.pause(); playing = false }
        .accessibilityElement()
        .accessibilityLabel("Video message")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { toggle() }
    }

    private func toggle() {
        guard let player else { return }
        if playing { player.pause() } else {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            player.play()
        }
        playing.toggle()
    }
}

/// A photo or video from chat, opened full screen.
struct MediaItem: Identifiable {
    let id: UUID
    let url: URL
    let video: Bool
}

/// Full screen, like Photos: swipe sideways through every photo and video in the chat, swipe down to close.
/// Photos pinch and double-tap to zoom; videos play with the system controls. Share saves or sends it on.
struct MediaViewer: View {
    let items: [MediaItem]
    @State private var current: UUID
    @State private var pull: CGFloat = 0   // how far it's being pulled down to close
    @Environment(\.dismiss) private var dismiss

    init(items: [MediaItem], start: UUID) {
        self.items = items
        _current = State(initialValue: start)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(1 - min(pull / 500, 0.6)).ignoresSafeArea()
            TabView(selection: $current) {
                ForEach(items) { item in
                    Group {
                        if item.video {
                            VideoPage(url: item.url, active: item.id == current, pull: $pull) { dismiss() }
                        } else if let img = UIImage(contentsOfFile: item.url.path) {
                            ZoomableImage(image: img, pull: $pull) { dismiss() }
                        }
                    }
                    .tag(item.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close")
                Spacer()
                if items.count > 1, let i = items.firstIndex(where: { $0.id == current }) {
                    Text("\(i + 1) of \(items.count)").font(.subheadline.weight(.semibold).monospacedDigit())
                }
                Spacer()
                if let item = items.first(where: { $0.id == current }) {
                    ShareLink(item: item.url) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("Share")
                }
            }
            .font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.top, 8)
            .background(alignment: .top) { LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).frame(height: 90).ignoresSafeArea() }
            .opacity(pull > 8 ? 0 : 1)
            .animation(.easeOut(duration: 0.15), value: pull > 8)
        }
        .preferredColorScheme(.dark)
    }
}

/// A video page in the viewer: plays while it's the one showing, follows your finger down to close.
struct VideoPage: View {
    let url: URL
    let active: Bool
    @Binding var pull: CGFloat
    let close: () -> Void
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .offset(y: pull)
            .simultaneousGesture(DragGesture(minimumDistance: 20)
                .onChanged { v in if v.translation.height > abs(v.translation.width) { pull = v.translation.height } }
                .onEnded { v in
                    if pull > 110 || v.predictedEndTranslation.height > 320 { close() }
                    else { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { pull = 0 } }
                })
            .onAppear {
                if player == nil { player = AVPlayer(url: url) }
                if active { play() }
            }
            .onChange(of: active) { if $0 { play() } else { player?.pause() } }
            .onDisappear { player?.pause() }
    }

    private func play() {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player?.play()
    }
}

/// A photo you can pinch, pan and double-tap, like Photos. At normal size, pulling it down closes the viewer.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    @Binding var pull: CGFloat
    let close: () -> Void

    func makeUIView(context: Context) -> UIScrollView {
        let s = UIScrollView()
        s.delegate = context.coordinator
        s.minimumZoomScale = 1; s.maximumZoomScale = 5
        s.showsVerticalScrollIndicator = false; s.showsHorizontalScrollIndicator = false
        s.contentInsetAdjustmentBehavior = .never
        s.alwaysBounceVertical = true   // so it can be pulled down
        let v = UIImageView(image: image)
        v.frame = .zero   // not the image's pixel size; the autoresizing below grows it to the screen
        v.contentMode = .scaleAspectFit
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]   // fills the scroll view as it gets its size
        v.isAccessibilityElement = true; v.accessibilityLabel = "Photo"; v.accessibilityIdentifier = "fullPhoto"
        s.addSubview(v)
        context.coordinator.view = v
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTap(_:)))
        tap.numberOfTapsRequired = 2
        s.addGestureRecognizer(tap)
        return s
    }
    func updateUIView(_ s: UIScrollView, context: Context) { context.coordinator.parent = self }
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor final class Coordinator: NSObject, UIScrollViewDelegate {
        var parent: ZoomableImage
        weak var view: UIView?
        init(parent: ZoomableImage) { self.parent = parent }
        func viewForZooming(in s: UIScrollView) -> UIView? { view }
        func scrollViewDidScroll(_ s: UIScrollView) {
            guard s.zoomScale <= 1.01 else { return }
            let p = max(0, -s.contentOffset.y)
            if p != parent.pull { parent.pull = p }
        }
        func scrollViewWillEndDragging(_ s: UIScrollView, withVelocity v: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
            guard s.zoomScale <= 1.01 else { return }
            if s.contentOffset.y < -100 || (v.y < -1 && s.contentOffset.y < -20) { parent.close() }
        }
        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard let s = g.view as? UIScrollView else { return }
            if s.zoomScale > 1 { s.setZoomScale(1, animated: true); return }
            let p = g.location(in: view), w = s.bounds.width / 2.5, h = s.bounds.height / 2.5
            s.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
        }
    }
}

/// A video in the thread: its first frame with a play button. Tapping opens it full screen.
struct VideoThumb: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            Image(systemName: "play.fill").font(.system(size: 26, weight: .bold)).foregroundColor(.white)
                .frame(width: 56, height: 56).background(.black.opacity(0.35), in: Circle())
        }
        .task {
            // The other phone may still be downloading it.
            while !FileManager.default.fileExists(atPath: url.path) { try? await Task.sleep(for: .seconds(1)) }
            image = await Task.detached { [url] in
                let g = AVAssetImageGenerator(asset: AVURLAsset(url: url))
                g.appliesPreferredTrackTransform = true
                return (try? g.copyCGImage(at: .zero, actualTime: nil)).map { UIImage(cgImage: $0) }
            }.value
        }
    }
}

struct PlayerLayer: UIViewRepresentable {
    let player: AVPlayer
    final class V: UIView { override class var layerClass: AnyClass { AVPlayerLayer.self } }
    func makeUIView(context: Context) -> V {
        let v = V()
        (v.layer as! AVPlayerLayer).videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ v: V, context: Context) { (v.layer as! AVPlayerLayer).player = player }
}

#if targetEnvironment(simulator)
/// The simulator has no camera: a 2-second clip of a beating heart stands in for a selfie video.
enum FakeVideo {
    /// A tall test photo (sky and a heart) standing in for the camera.
    static func photo() -> URL? {
        let size = CGSize(width: 900, height: 1200)
        let img = UIGraphicsImageRenderer(size: size).image { c in
            UIColor(red: 0.55, green: 0.75, blue: 0.95, alpha: 1).setFill(); c.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.85, green: 0.15, blue: 0.3, alpha: 1).setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 300, y: 450, width: 300, height: 300))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        guard let data = img.jpegData(compressionQuality: 0.8), (try? data.write(to: url)) != nil else { return nil }
        return url
    }

    static func make() async -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return nil }
        let size = 240
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size, AVVideoHeightKey: size])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: size, kCVPixelBufferHeightKey as String: size])
        w.add(input)
        guard w.startWriting() else { return nil }
        w.startSession(atSourceTime: .zero)
        for f in 0..<30 {
            while !input.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(10)) }
            var buf: CVPixelBuffer?
            CVPixelBufferCreate(nil, size, size, kCVPixelFormatType_32ARGB, nil, &buf)
            guard let buf else { continue }
            CVPixelBufferLockBaseAddress(buf, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buf), width: size, height: size, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(buf), space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
                ctx.setFillColor(UIColor(red: 0.98, green: 0.8, blue: 0.85, alpha: 1).cgColor)
                ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
                let r = 50 + 14 * sin(Double(f) / 30 * .pi * 4)
                ctx.setFillColor(UIColor(red: 0.8, green: 0.1, blue: 0.2, alpha: 1).cgColor)
                ctx.fillEllipse(in: CGRect(x: 120 - r, y: 120 - r, width: 2 * r, height: 2 * r))
            }
            CVPixelBufferUnlockBaseAddress(buf, [])
            adaptor.append(buf, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: 15))
        }
        input.markAsFinished()
        await w.finishWriting()
        return w.status == .completed ? url : nil
    }
}
#endif
