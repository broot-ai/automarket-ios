import SwiftUI
import AVFoundation
import Vision

/// Съёмка по шаблону: белая рамка и контур машины под каждый ракурс.
/// После снимка нейросеть на телефоне (Vision) проверяет, что в кадре действительно автомобиль.
struct CarCaptureView: View {
    var onDone: ([DraftPhoto]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var camera = CameraController()
    @State private var index = 0
    @State private var shots: [String: DraftPhoto] = [:]
    @State private var warning: String?
    @State private var flash = false
    @State private var checking = false

    enum Silhouette { case front, rear, side, threeQuarter, interior, dash, trunk }
    struct Angle: Identifiable { let id: String; let title: String; let hint: String; let shape: Silhouette; let mirrored: Bool }
    static let angles: [Angle] = [
        .init(id: "front34", title: "Спереди 3/4", hint: "Встаньте у переднего угла, в кадре перед и бок", shape: .threeQuarter, mirrored: false),
        .init(id: "front", title: "Спереди", hint: "Ровно по центру, фары на одной высоте", shape: .front, mirrored: false),
        .init(id: "left", title: "Левый бок", hint: "Отойдите на 4–5 шагов, машина целиком", shape: .side, mirrored: false),
        .init(id: "rear34", title: "Сзади 3/4", hint: "Задний угол, видны фонари и бок", shape: .threeQuarter, mirrored: true),
        .init(id: "rear", title: "Сзади", hint: "Ровно по центру, номер можно не закрывать", shape: .rear, mirrored: false),
        .init(id: "right", title: "Правый бок", hint: "Машина целиком, колёса в рамке", shape: .side, mirrored: true),
        .init(id: "interior", title: "Салон", hint: "С заднего сиденья или через открытую дверь", shape: .interior, mirrored: false),
        .init(id: "dash", title: "Приборная панель", hint: "Заведите машину — видно пробег и отсутствие ошибок", shape: .dash, mirrored: false),
        .init(id: "trunk", title: "Багажник", hint: "Откройте багажник, снимайте сверху", shape: .trunk, mirrored: false),
    ]

    private var angle: Angle { Self.angles[index] }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if camera.available {
                CameraPreview(session: camera.session).ignoresSafeArea()
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "camera.fill").font(.largeTitle)
                    Text(camera.error ?? "Камера недоступна").multilineTextAlignment(.center)
                }
                .foregroundStyle(.white.opacity(0.7)).padding(40)
            }
            guide.allowsHitTesting(false)
            Color.white.opacity(flash ? 0.8 : 0).ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 0) {
                topBar
                Spacer()
                bottomBar
            }
        }
        .statusBarHidden()
        .task { await camera.start() }
        .onDisappear { camera.stop() }
    }

    /// Белая рамка + контур машины
    private var guide: some View {
        GeometryReader { g in
            let w = g.size.width * 0.88
            let h = angle.shape == .front || angle.shape == .rear ? w * 0.78 : w * 0.56
            ZStack {
                RoundedRectangle(cornerRadius: 28).stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: 3, dash: [14, 8]))
                    .frame(width: w, height: h)
                CarOutline(shape: angle.shape)
                    .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .frame(width: w * 0.86, height: h * 0.8)
                    .scaleEffect(x: angle.mirrored ? -1 : 1)
                // затемнение вне рамки
                Rectangle().fill(.black.opacity(0.35))
                    .mask { ZStack { Rectangle(); RoundedRectangle(cornerRadius: 28).frame(width: w, height: h).blendMode(.destinationOut) }.compositingGroup() }
            }
            .frame(width: g.size.width, height: g.size.height)
            .animation(.spring(response: 0.4), value: index)
        }
    }

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack {
                GlassIconButton(icon: "xmark") { finish() }
                Spacer()
                Text("\(shots.count) из \(Self.angles.count)").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8).glassEffect(.regular, in: .capsule)
                Spacer()
                GlassIconButton(icon: "checkmark", tint: Theme.success) { finish() }
            }
            VStack(spacing: 4) {
                Text(angle.title).font(.title2.bold()).foregroundStyle(.white)
                Text(angle.hint).font(.footnote).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center)
                if let warning {
                    Label(warning, systemImage: "exclamationmark.triangle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.warning).padding(.top, 4)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 20))
        }
        .padding(.horizontal, 16).padding(.top, 8)
    }

    private var bottomBar: some View {
        VStack(spacing: 14) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(Self.angles.enumerated()), id: \.element.id) { i, a in
                            Button { withAnimation { index = i; warning = nil } } label: {
                                ZStack {
                                    if let img = shots[a.id]?.image { Image(uiImage: img).resizable().scaledToFill() }
                                    else { Color.white.opacity(0.08); Image(systemName: "car.side").foregroundStyle(.white.opacity(0.6)) }
                                }
                                .frame(width: 58, height: 44).clipShape(.rect(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(i == index ? Theme.accent : .white.opacity(0.25), lineWidth: i == index ? 2.5 : 1))
                                .overlay(alignment: .topTrailing) { if shots[a.id] != nil { Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, Theme.success).offset(x: 5, y: -5) } }
                            }
                            .id(i)
                            .accessibilityLabel(a.title)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 6)
                }
                .onChange(of: index) { _, i in withAnimation { proxy.scrollTo(i, anchor: .center) } }
            }
            Button { Task { await shoot() } } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 78, height: 78)
                    Circle().fill(checking ? Color.gray : .white).frame(width: 64, height: 64)
                    if checking { ProgressView() }
                }
            }
            .disabled(!camera.available || checking)
            .accessibilityLabel("Сделать снимок: \(angle.title)")
        }
        .padding(.bottom, 24)
    }

    private func shoot() async {
        checking = true; defer { checking = false }
        withAnimation(.easeOut(duration: 0.08)) { flash = true }
        Haptics.tap(.medium)
        guard let data = await camera.capture() else { flash = false; warning = "Не удалось сделать снимок"; return }
        withAnimation(.easeIn(duration: 0.25)) { flash = false }
        guard var p = DraftPhoto.make(from: data) else { return }
        // проверка: есть ли автомобиль в кадре (для салона и панели — пропускаем)
        if [.front, .rear, .side, .threeQuarter].contains(angle.shape), let img = p.image, !(await VehicleDetector.containsVehicle(img)) {
            p.warning = "Машина не распознана"
            warning = "Похоже, автомобиля нет в кадре. Переснимите или оставьте как есть."
            Haptics.tap(.warning)
        } else { warning = nil }
        shots[angle.id] = p
        if warning == nil, let next = Self.angles.indices.first(where: { $0 > index && shots[Self.angles[$0].id] == nil }) {
            withAnimation(.spring) { index = next }
        }
    }

    private func finish() {
        onDone(Self.angles.compactMap { shots[$0.id] })
        dismiss()
    }
}

/// Контуры машины под ракурс (упрощённые силуэты)
struct CarOutline: SwiftUI.Shape {
    var shape: CarCaptureView.Silhouette
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height, x = r.minX, y = r.minY
        func pt(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: x + a * w, y: y + b * h) }
        switch shape {
        case .side:
            p.move(to: pt(0.02, 0.72))
            p.addLine(to: pt(0.03, 0.52)); p.addQuadCurve(to: pt(0.2, 0.42), control: pt(0.05, 0.44))
            p.addLine(to: pt(0.33, 0.38)); p.addQuadCurve(to: pt(0.62, 0.2), control: pt(0.45, 0.2))
            p.addQuadCurve(to: pt(0.82, 0.4), control: pt(0.74, 0.22))
            p.addQuadCurve(to: pt(0.98, 0.5), control: pt(0.96, 0.42)); p.addLine(to: pt(0.98, 0.72))
            p.addLine(to: pt(0.86, 0.72)); p.addArc(center: pt(0.78, 0.72), radius: w * 0.08, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
            p.addLine(to: pt(0.3, 0.72)); p.addArc(center: pt(0.22, 0.72), radius: w * 0.08, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
            p.closeSubpath()
            p.addEllipse(in: CGRect(origin: pt(0.15, 0.62), size: CGSize(width: w * 0.14, height: w * 0.14)))
            p.addEllipse(in: CGRect(origin: pt(0.71, 0.62), size: CGSize(width: w * 0.14, height: w * 0.14)))
        case .front, .rear:
            p.move(to: pt(0.08, 0.85)); p.addLine(to: pt(0.06, 0.55))
            p.addQuadCurve(to: pt(0.2, 0.42), control: pt(0.08, 0.44)); p.addLine(to: pt(0.28, 0.14))
            p.addQuadCurve(to: pt(0.72, 0.14), control: pt(0.5, 0.08)); p.addLine(to: pt(0.8, 0.42))
            p.addQuadCurve(to: pt(0.94, 0.55), control: pt(0.92, 0.44)); p.addLine(to: pt(0.92, 0.85)); p.closeSubpath()
            p.addRoundedRect(in: CGRect(origin: pt(0.1, 0.5), size: CGSize(width: w * 0.18, height: h * 0.08)), cornerSize: CGSize(width: 6, height: 6))
            p.addRoundedRect(in: CGRect(origin: pt(0.72, 0.5), size: CGSize(width: w * 0.18, height: h * 0.08)), cornerSize: CGSize(width: 6, height: 6))
            p.addRoundedRect(in: CGRect(origin: pt(shape == .front ? 0.32 : 0.36, shape == .front ? 0.6 : 0.62), size: CGSize(width: w * (shape == .front ? 0.36 : 0.28), height: h * 0.1)), cornerSize: CGSize(width: 4, height: 4))
        case .threeQuarter:
            p.move(to: pt(0.04, 0.78)); p.addLine(to: pt(0.04, 0.55)); p.addQuadCurve(to: pt(0.14, 0.44), control: pt(0.05, 0.46))
            p.addLine(to: pt(0.3, 0.42)); p.addQuadCurve(to: pt(0.55, 0.2), control: pt(0.4, 0.22))
            p.addQuadCurve(to: pt(0.8, 0.36), control: pt(0.72, 0.2)); p.addQuadCurve(to: pt(0.97, 0.5), control: pt(0.95, 0.4))
            p.addLine(to: pt(0.96, 0.78)); p.closeSubpath()
            p.addEllipse(in: CGRect(origin: pt(0.12, 0.66), size: CGSize(width: w * 0.12, height: w * 0.12)))
            p.addEllipse(in: CGRect(origin: pt(0.74, 0.66), size: CGSize(width: w * 0.12, height: w * 0.12)))
        case .interior, .dash:
            p.addRoundedRect(in: CGRect(origin: pt(0.1, 0.35), size: CGSize(width: w * 0.8, height: h * 0.4)), cornerSize: CGSize(width: 18, height: 18))
            p.addEllipse(in: CGRect(origin: pt(0.2, 0.42), size: CGSize(width: w * 0.22, height: w * 0.22)))
        case .trunk:
            p.addRoundedRect(in: CGRect(origin: pt(0.12, 0.25), size: CGSize(width: w * 0.76, height: h * 0.55)), cornerSize: CGSize(width: 24, height: 24))
        }
        return p
    }
}

/// Распознавание «есть ли машина в кадре» — локально на телефоне, без интернета
enum VehicleDetector {
    static func containsVehicle(_ img: UIImage) async -> Bool {
        guard let cg = img.cgImage else { return true }
        return await withCheckedContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async {
                let req = VNClassifyImageRequest()
                try? VNImageRequestHandler(cgImage: cg).perform([req])
                let labels = (req.results ?? []).filter { $0.confidence > 0.1 }.map { $0.identifier.lowercased() }
                let keys = ["car", "vehicle", "automobile", "sedan", "suv", "truck", "jeep", "convertible", "minivan", "sports_car", "wheel", "tire"]
                c.resume(returning: labels.isEmpty || labels.contains { l in keys.contains { l.contains($0) } })
            }
        }
    }
}

// MARK: - Камера

@Observable
final class CameraController: NSObject, AVCapturePhotoCaptureDelegate {
    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCapturePhotoOutput()
    @ObservationIgnored private var cont: CheckedContinuation<Data?, Never>?
    var available = false
    var error: String?

    @MainActor
    func start() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else { error = "Нет доступа к камере. Разрешите его в Настройках."; return }
        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), let input = try? AVCaptureDeviceInput(device: dev) else {
            error = "Камера недоступна на этом устройстве"; return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        let s = session
        DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
        available = true
    }
    func stop() { let s = session; DispatchQueue.global().async { s.stopRunning() } }

    func capture() async -> Data? {
        await withCheckedContinuation { c in
            cont = c
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        cont?.resume(returning: photo.fileDataRepresentation()); cont = nil
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView(); v.preview.session = session; v.preview.videoGravity = .resizeAspectFill; return v
    }
    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
