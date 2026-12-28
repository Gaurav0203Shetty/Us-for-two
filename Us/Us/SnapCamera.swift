import SwiftUI
import AVFoundation

/// P1 take a photo, P2 check it and send. Camera only, never the photo library.
struct SnapCamera: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = Camera()
    @State private var photo: UIImage?
    @State private var caption = ""

    @State private var screen = CGSize(width: 390, height: 844)

    var body: some View {
        let partner = model.who.partner
        ZStack {
            // Full screen, keyboard included, so the frame never moves and matches the crop maths below.
            GeometryReader { g in
                let r = Self.frame(in: g.size)
                ZStack(alignment: .topLeading) {
                    Color.black
                    if let photo {
                        // Exactly what lands on their widget: the same card the widget draws.
                        SnapCard(snap: Snap(imageFile: "", caption: caption, at: .now), image: photo, name: model.who.name)
                            .frame(width: r.width, height: r.height)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .offset(x: r.minX, y: r.minY)
                            .accessibilityElement(children: .combine).accessibilityIdentifier("snapPreview")
                    } else if camera.available {
                        CameraPreview(session: camera.session)
                        WidgetCutout(rect: r).fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
                        RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.9), lineWidth: 2)
                            .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                    } else {
                        Text("No camera on this device").foregroundColor(.white.opacity(0.7)).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .onAppear { screen = g.size }
                .onChange(of: g.size) { screen = $0 }
            }
            .ignoresSafeArea()

            VStack {
                HStack {
                    Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 40, height: 40).background(.ultraThinMaterial, in: Circle()) }
                    Spacer()
                    Text("To \(partner.name)’s widget").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(height: 32).background(.ultraThinMaterial, in: Capsule())
                    Spacer()
                    Color.clear.frame(width: 40, height: 40)
                }
                Spacer()
                TextField("Add a few words", text: $caption)
                    .font(.body.weight(.semibold)).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).frame(height: 44).background(.ultraThinMaterial, in: Capsule())
                    .onChange(of: caption) { caption = String($0.prefix(40)) }
                if photo != nil {
                    Text("Shows on \(partner.their) widget until your next snap. Only \(partner.name) sees it.")
                        .font(.footnote).multilineTextAlignment(.center).padding(.top, 10)
                    HStack {
                        Button("Retake") { photo = nil }.font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 54).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.button))
                        Button { send() } label: { Label("Send", systemImage: "arrow.up").font(.body.weight(.semibold)) }
                            .frame(maxWidth: .infinity, minHeight: 54).foregroundColor(.usOnTint)
                            .background(Color.usTint, in: RoundedRectangle(cornerRadius: Radius.button))
                    }
                    .padding(.top, 16)
                } else {
                    HStack {
                        Color.clear.frame(width: 52, height: 52)
                        Spacer()
                        Button { camera.capture { photo = Self.crop($0, screen: screen) } } label: {
                            Circle().fill(.white).frame(width: 72, height: 72).overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 4).padding(-6))
                        }
                        .disabled(!camera.available)
                        Spacer()
                        Button { camera.flip() } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera").frame(width: 52, height: 52).background(.ultraThinMaterial, in: Circle())
                        }
                    }
                    .padding(.top, 20)
                }
            }
            .padding(20)
        }
        .foregroundColor(.white)
        .task {
            await camera.start()
            #if targetEnvironment(simulator)   // no camera here: a full-size 12 MP stand-in so tests exercise the real path
            if !camera.available { photo = Self.crop(UIGraphicsImageRenderer(size: CGSize(width: 3024, height: 4032)).image { c in
                UIColor.systemPink.setFill(); c.fill(CGRect(x: 0, y: 0, width: 3024, height: 4032)) }, screen: screen) }
            #endif
        }
        .onDisappear { camera.session.stopRunning() }
    }

    /// The widget-shaped frame on screen: square like the widget, a little above centre so the controls fit under it.
    static func frame(in size: CGSize) -> CGRect {
        let side = max(0, min(size.width - 40, size.height * 0.48))
        return CGRect(x: (size.width - side) / 2, y: size.height * 0.42 - side / 2, width: side, height: side)
    }

    /// Just what was inside the frame, in the photo's own pixels. The preview fills the screen the same way
    /// (aspect fill, centred), so a screen point maps straight onto the photo. At most 1000 px: widgets get
    /// ~30 MB and a full 12 MP photo decodes to ~48 MB, which leaves the widget blank.
    static func crop(_ img: UIImage, screen: CGSize) -> UIImage {
        let r = frame(in: screen), w = img.size.width, h = img.size.height
        let s = max(screen.width / w, screen.height / h)   // photo → screen scale
        let side = min(r.width / s, w, h)
        let x = min(max(0, (r.midX - screen.width / 2) / s + w / 2 - side / 2), w - side)
        let y = min(max(0, (r.midY - screen.height / 2) / s + h / 2 - side / 2), h - side)
        let out = min(side, 1000), k = out / side
        let px = UIGraphicsImageRendererFormat(); px.scale = 1   // pixels, not 3× screen points
        return UIGraphicsImageRenderer(size: CGSize(width: out, height: out), format: px).image { _ in
            img.draw(in: CGRect(x: -x * k, y: -y * k, width: w * k, height: h * k))   // draw() applies the camera's rotation
        }
    }

    private func send() {
        guard let photo, let data = photo.jpegData(compressionQuality: 0.7) else { return }   // already cropped and small
        let file = "snaps/mine.jpg"
        let url = SnapFiles.url(file)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url)
        model.me.snap = Snap(imageFile: file, caption: caption, at: .now)
        Sync.shared.send(.snap)
        model.chatLine("You sent a snap to \(model.who.partner.their) widget")
        model.show("On \(model.who.partner.name)’s widget now")
        dismiss()
    }
}

@MainActor final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private var position = AVCaptureDevice.Position.back
    private var done: ((UIImage) -> Void)?
    @Published var available = false

    func start() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else { return }
        configure()
        nonisolated(unsafe) let s = session   // startRunning blocks, so keep it off the main thread
        DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
    }

    private func configure() {
        session.beginConfiguration()
        session.inputs.forEach { session.removeInput($0) }
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
           let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
            available = true
        }
        if session.outputs.isEmpty, session.canAddOutput(output) { session.addOutput(output) }
        // Photo proportions (4:3) for the preview too, so the frame shows exactly what the photo will hold.
        if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
        session.commitConfiguration()
    }

    func flip() { position = position == .back ? .front : .back; configure() }

    func capture(_ done: @escaping (UIImage) -> Void) {
        self.done = done
        output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else { return }
        Task { @MainActor in self.done?(image) }
    }
}

/// The screen with a widget-shaped hole: fill it even-odd to dim everything outside the frame.
struct WidgetCutout: Shape {
    let rect: CGRect
    func path(in r: CGRect) -> Path {
        var p = Path(r)
        p.addRoundedRect(in: rect, cornerSize: CGSize(width: 24, height: 24), style: .continuous)
        return p
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        let layer = v.layer as! AVCaptureVideoPreviewLayer
        layer.session = session
        layer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
