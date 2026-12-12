import SwiftUI

/// What the headphones card is saying.
struct HeadphonesAlert: Equatable {
    enum Kind: Equatable {
        case connected
        case disconnected
        case lowBattery
    }

    var address: String
    var name: String
    var battery: Int?
    var kind: Kind
}

/// Colours for the drawn headphones, picked in Customise.
enum HeadphonesFinish: String, CaseIterable, Identifiable {
    case black
    case whiteSmoke
    case blue
    case green
    case sand

    var id: String { rawValue }

    var label: String {
        switch self {
        case .black: return "Black"
        case .whiteSmoke: return "White Smoke"
        case .blue: return "Blue"
        case .green: return "Green"
        case .sand: return "Sand"
        }
    }

    var colours: HeadphonesColours {
        switch self {
        case .black:
            return HeadphonesColours(
                shell: RGB(0.30, 0.30, 0.32), cushion: RGB(0.19, 0.19, 0.20),
                band: RGB(0.30, 0.30, 0.32), pad: RGB(0.18, 0.18, 0.19),
                metal: RGB(0.64, 0.65, 0.68), rim: 0.26
            )
        case .whiteSmoke:
            return HeadphonesColours(
                shell: RGB(0.86, 0.85, 0.82), cushion: RGB(0.74, 0.73, 0.70),
                band: RGB(0.84, 0.83, 0.80), pad: RGB(0.66, 0.65, 0.62),
                metal: RGB(0.74, 0.74, 0.76), rim: 0.10
            )
        case .blue:
            return HeadphonesColours(
                shell: RGB(0.50, 0.58, 0.69), cushion: RGB(0.40, 0.47, 0.57),
                band: RGB(0.48, 0.56, 0.67), pad: RGB(0.36, 0.42, 0.51),
                metal: RGB(0.74, 0.76, 0.80), rim: 0.14
            )
        case .green:
            return HeadphonesColours(
                shell: RGB(0.42, 0.49, 0.42), cushion: RGB(0.32, 0.38, 0.32),
                band: RGB(0.40, 0.47, 0.40), pad: RGB(0.29, 0.34, 0.29),
                metal: RGB(0.72, 0.72, 0.68), rim: 0.14
            )
        case .sand:
            return HeadphonesColours(
                shell: RGB(0.80, 0.72, 0.62), cushion: RGB(0.68, 0.60, 0.51),
                band: RGB(0.78, 0.70, 0.60), pad: RGB(0.62, 0.55, 0.47),
                metal: RGB(0.80, 0.76, 0.70), rim: 0.10
            )
        }
    }
}

struct RGB: Equatable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// Darker below 1, towards white above it.
    func shade(_ k: Double) -> Color {
        if k <= 1 {
            let k = max(0, k)
            return Color(red: r * k, green: g * k, blue: b * k)
        }
        let w = min(1, (k - 1) * 0.9)
        return Color(red: r + (1 - r) * w, green: g + (1 - g) * w, blue: b + (1 - b) * w)
    }
}

struct HeadphonesColours: Equatable {
    var shell: RGB
    var cushion: RGB
    var band: RGB
    var pad: RGB
    var metal: RGB
    /// How bright the outline is, so dark headphones stand out on black.
    var rim: Double
}

/// Stops the spin and the battery ring filling, for snapshots.
enum HeadphonesMotion {
    nonisolated(unsafe) static var still = false
}

/// How far round the headphones are, in degrees, `t` seconds after the card
/// appears: a fast spin that slows into a gentle turn.
enum HeadphonesSpin {
    static let rest = -36.0

    static func yaw(at t: Double) -> Double {
        let t = max(0, t)
        return rest + 34 * t - 360 * exp(-3.2 * t)
    }

    /// A flat photo can't go all the way round, so it spins in (showing
    /// its mirror image halfway, like a card) and then sways side to side.
    static let photoRest = -16.0

    static func photoAngle(at t: Double) -> Double {
        let t = max(0, t)
        let spin = 360 * exp(-3.4 * t)
        let sway = 20 * sin(1.7 * t - 0.6) * (1 - exp(-1.6 * t))
        return spin + sway
    }
}

/// "Bose QC Headphones · 80%" and a Test button, in Customise.
struct HeadphonesStatusRow: View {
    let service: HeadphonesService?
    let test: (@MainActor () -> Void)?

    var body: some View {
        LabeledContent("Connected") {
            HStack(spacing: 10) {
                if let service {
                    HeadphonesStatusText(service: service)
                } else {
                    Text("None").foregroundStyle(.secondary)
                }
                if let test {
                    Button("Test") { test() }
                }
            }
        }
    }
}

private struct HeadphonesStatusText: View {
    @ObservedObject var service: HeadphonesService

    var body: some View {
        Text(line)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private var line: String {
        guard service.isRunning else { return "Off" }
        guard let first = service.first else { return "None" }
        if let level = first.battery { return "\(first.name) · \(level)%" }
        return first.name
    }
}

/// The picture used on the card: the drawing, or your photo with
/// Choose Photo, Remove and what happened to it.
struct HeadphonesPictureRow: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var photo = HeadphonesPhoto.shared

    var body: some View {
        LabeledContent("Picture") {
            HStack(spacing: 10) {
                if photo.isWorking {
                    ProgressView()
                        .controlSize(.small)
                    Text("Cutting out…")
                        .foregroundStyle(.secondary)
                } else if let picture = photo.image {
                    Image(nsImage: picture)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 34, height: 34)
                    Picker("", selection: $settings.headphonesUsePhoto) {
                        Text("Photo").tag(true)
                        Text("Drawing").tag(false)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                } else {
                    Text("Drawing")
                        .foregroundStyle(.secondary)
                }
                Button(photo.image == nil ? "Choose Photo…" : "Change…") { photo.choose() }
                    .disabled(photo.isWorking)
                if photo.image != nil {
                    Button("Remove") { photo.remove() }
                        .disabled(photo.isWorking)
                }
            }
        }
        if let message = photo.message {
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - The card

/// The notch dropped into a card, like AirPods on iPhone: the headphones
/// spinning on the left, the name in the middle, the battery on the right.
struct HeadphonesPopView: View {
    @ObservedObject var viewModel: NotchViewModel
    let info: HeadphonesAlert
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var photo = HeadphonesPhoto.shared

    var body: some View {
        let size = viewModel.bodySize
        let notch = viewModel.notchSize
        let side = (size.width - notch.width) / 2
        let art = max(40, min(size.height - 10, side - 16))

        ZStack(alignment: .top) {
            HStack(spacing: 0) {
                artwork
                    .frame(width: art, height: art)
                Spacer(minLength: 0)
                battery
                    .frame(width: 52, height: 52)
                    .padding(.trailing, max(0, (side - 16 - 52) / 2))
            }
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)

            words
                .frame(width: max(120, size.width - 2 * (art + 14)))
                .frame(height: size.height - notch.height)
                .padding(.top, notch.height - 4)
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if settings.headphonesUsePhoto, let picture = photo.image {
            HeadphonesPhotoArt(
                image: picture,
                spins: info.kind != .disconnected,
                dim: info.kind == .disconnected
            )
        } else {
            HeadphonesArt(
                finish: settings.headphonesFinish,
                spins: info.kind != .disconnected,
                dim: info.kind == .disconnected
            )
        }
    }

    @ViewBuilder
    private var battery: some View {
        if info.kind != .disconnected, let level = info.battery {
            HeadphonesBatteryRing(percent: level)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
        } else if info.kind == .disconnected {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.45))
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.white.opacity(0.08)))
        }
    }

    private var words: some View {
        VStack(spacing: 2) {
            Text(info.name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(status)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(statusColour)
                .lineLimit(1)
        }
        .animation(.easeOut(duration: 0.2), value: info)
    }

    private var isLow: Bool {
        (info.battery ?? 100) <= 20
    }

    private var status: String {
        switch info.kind {
        case .connected:
            return isLow ? "Connected · battery low" : "Connected"
        case .disconnected:
            return "Disconnected"
        case .lowBattery:
            return "Battery low · charge soon"
        }
    }

    private var statusColour: Color {
        switch info.kind {
        case .connected:
            return isLow ? HeadphonesBatteryRing.red : Color.white.opacity(0.55)
        case .disconnected:
            return Color.white.opacity(0.45)
        case .lowBattery:
            return HeadphonesBatteryRing.red
        }
    }
}

/// A ring that fills to the battery level, green or red when low.
struct HeadphonesBatteryRing: View {
    let percent: Int
    @State private var drawn = HeadphonesMotion.still

    static let green = Color(red: 0.20, green: 0.84, blue: 0.40)
    static let red = Color(red: 1.0, green: 0.28, blue: 0.24)

    private var colour: Color {
        percent <= 20 ? Self.red : Self.green
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(colour.opacity(0.22), lineWidth: 4.5)
            Circle()
                .trim(from: 0, to: drawn ? CGFloat(percent) / 100 : 0)
                .stroke(colour, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: colour.opacity(0.5), radius: 4)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(percent)")
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())
                Text("%")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
            }
            .foregroundStyle(Color.white)
        }
        .padding(3)
        .animation(.easeInOut(duration: 0.5), value: percent)
        .onAppear {
            guard !drawn else { return }
            withAnimation(.easeOut(duration: 0.9).delay(0.35)) { drawn = true }
        }
    }
}

// MARK: - The headphones

/// Over-ear headphones drawn in 3D, turning slowly after a fast spin in.
struct HeadphonesArt: View {
    let finish: HeadphonesFinish
    var spins = true
    var dim = false
    /// A fixed angle in degrees instead of spinning.
    var angle: Double?
    @State private var start = Date()

    var body: some View {
        Group {
            if let angle {
                HeadphonesCanvas(yaw: angle, finish: finish)
            } else if spins && !HeadphonesMotion.still {
                TimelineView(.animation) { context in
                    HeadphonesCanvas(yaw: HeadphonesSpin.yaw(at: context.date.timeIntervalSince(start)), finish: finish)
                }
            } else {
                HeadphonesCanvas(yaw: HeadphonesSpin.rest, finish: finish)
            }
        }
        .saturation(dim ? 0 : 1)
        .opacity(dim ? 0.5 : 1)
    }
}

/// Your own photo of your headphones, turning in 3D.
struct HeadphonesPhotoArt: View {
    let image: NSImage
    var spins = true
    var dim = false
    /// A fixed angle in degrees instead of moving.
    var angle: Double?
    @State private var start = Date()

    var body: some View {
        Group {
            if let angle {
                HeadphonesPhotoFrame(image: image, angle: angle)
            } else if spins && !HeadphonesMotion.still {
                TimelineView(.animation) { context in
                    HeadphonesPhotoFrame(image: image, angle: HeadphonesSpin.photoAngle(at: context.date.timeIntervalSince(start)))
                }
            } else {
                HeadphonesPhotoFrame(image: image, angle: HeadphonesSpin.photoRest)
            }
        }
        .saturation(dim ? 0 : 1)
        .opacity(dim ? 0.5 : 1)
    }
}

struct HeadphonesPhotoFrame: View {
    let image: NSImage
    let angle: Double

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Ellipse()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: side * 0.72, height: side * 0.11)
                    .blur(radius: side * 0.05)
                    .offset(y: side * 0.42)
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: side * 0.9, height: side * 0.9)
                    .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                    .shadow(color: Color.black.opacity(0.55), radius: side * 0.04, y: side * 0.03)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

struct HeadphonesCanvas: View {
    let yaw: Double
    let finish: HeadphonesFinish

    var body: some View {
        Canvas { context, size in
            HeadphonesRenderer(yaw: yaw * .pi / 180, colours: finish.colours).draw(in: &context, size: size)
        }
    }
}

/// Draws the headphones from a few simple 3D shapes: two ear cups (an oval
/// drum each: cushion on the inside, shell on the outside) and a headband,
/// turned, lit and drawn back to front.
struct HeadphonesRenderer {
    let yaw: Double
    let colours: HeadphonesColours
    var pitch = 0.26

    private struct Point3 {
        var x: Double
        var y: Double
        var z: Double
    }

    private struct Frame {
        let cx: Double
        let cy: Double
        let scale: Double
        let camera = 5.0
    }

    private enum Part {
        case cup(Double)
        case band(Int)
    }

    // Sizes, with the headphones about 1.7 tall.
    private let cupX = 0.62
    private let cupY = -0.36
    private let cupA = 0.40
    private let cupB = 0.30
    private let cupT = 0.14
    private let bandY = 0.02
    private let bandH = 0.86
    private let segments = 56

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let unit = Double(min(size.width, size.height)) / 2
        let scale = unit * 0.95
        let frame = Frame(cx: Double(size.width) / 2, cy: Double(size.height) / 2 + 0.08 * scale, scale: scale)

        drawGlow(in: &context, frame: frame)

        var parts: [(depth: Double, part: Part)] = []
        for side in [-1.0, 1.0] {
            let centre = rotate(Point3(x: side * cupX, y: cupY, z: 0))
            parts.append((centre.z + 0.12, .cup(side)))
        }
        for index in 0..<segments {
            let s = (Double(index) + 0.5) / Double(segments) * .pi
            parts.append((rotate(bandCentre(s)).z, .band(index)))
        }
        parts.sort { $0.depth < $1.depth }
        for item in parts {
            switch item.part {
            case .cup(let side): drawCup(side: side, in: &context, frame: frame)
            case .band(let index): drawBand(index, in: &context, frame: frame)
            }
        }
    }

    // MARK: Maths

    private func rotate(_ p: Point3) -> Point3 {
        let cy = cos(yaw), sy = sin(yaw)
        let x1 = p.x * cy + p.z * sy
        let z1 = -p.x * sy + p.z * cy
        let cp = cos(pitch), sp = sin(pitch)
        return Point3(x: x1, y: p.y * cp - z1 * sp, z: p.y * sp + z1 * cp)
    }

    private func project(_ p: Point3, _ frame: Frame) -> CGPoint {
        let k = frame.camera / (frame.camera - p.z)
        return CGPoint(x: frame.cx + p.x * frame.scale * k, y: frame.cy - p.y * frame.scale * k)
    }

    /// How bright a surface facing `normal` (already turned) is.
    private func light(_ n: Point3) -> Double {
        let l = Point3(x: -0.42, y: 0.70, z: 0.58)
        let ll = sqrt(l.x * l.x + l.y * l.y + l.z * l.z)
        let diffuse = max(0, (n.x * l.x + n.y * l.y + n.z * l.z) / ll)
        let h = Point3(x: l.x / ll, y: l.y / ll, z: l.z / ll + 1)
        let hl = sqrt(h.x * h.x + h.y * h.y + h.z * h.z)
        let spec = pow(max(0, (n.x * h.x + n.y * h.y + n.z * h.z) / hl), 18)
        return 0.36 + 0.70 * diffuse + 0.55 * spec
    }

    // MARK: Glow

    private func drawGlow(in context: inout GraphicsContext, frame: Frame) {
        let floor = project(rotate(Point3(x: 0, y: -0.86, z: 0)), frame)
        let width = frame.scale * 1.5
        let height = frame.scale * 0.22
        var glow = context
        glow.addFilter(.blur(radius: frame.scale * 0.09))
        glow.fill(
            Path(ellipseIn: CGRect(x: floor.x - width / 2, y: floor.y - height / 2, width: width, height: height)),
            with: .color(Color.white.opacity(0.10))
        )
    }

    // MARK: Ear cups

    /// The cup's outline gets smaller towards each face, so it looks rounded.
    /// `u` runs from the cushion's face (0) to the shell's face (1).
    private func cupProfile(_ u: Double) -> Double {
        if u < 0.5 {
            let t = u / 0.5
            return 0.86 + 0.12 * sqrt(max(0, sin(t * .pi)))
        }
        let t = (u - 0.5) / 0.5
        return 0.82 + 0.18 * sqrt(max(0, 1 - t * t))
    }

    /// An oval a little squarer than an ellipse, like the real cups.
    private func cupOval(x: Double, size r: Double, frame: Frame) -> Path {
        var path = Path()
        let count = 40
        for j in 0..<count {
            let a = Double(j) / Double(count) * 2 * .pi
            let sy = squarish(sin(a))
            let sz = squarish(cos(a))
            let point = project(rotate(Point3(x: x, y: cupY + cupA * r * sy, z: cupB * r * sz)), frame)
            if j == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }

    private func squarish(_ v: Double) -> Double {
        let p = pow(abs(v), 0.78)
        return v < 0 ? -p : p
    }

    private func drawCup(side: Double, in context: inout GraphicsContext, frame: Frame) {
        let outward = rotate(Point3(x: side, y: 0, z: 0))
        let shellFacing = outward.z > 0
        let steps = 12

        // The drum's side, back to front.
        for k in 0...steps {
            let f = Double(k) / Double(steps)
            let u = shellFacing ? f : 1 - f
            let x = side * (cupX - cupT + 2 * cupT * u)
            let r = cupProfile(u)
            let base = u < 0.5 ? colours.cushion : colours.shell
            let top = project(rotate(Point3(x: x, y: cupY + cupA * r, z: 0)), frame)
            let bottom = project(rotate(Point3(x: x, y: cupY - cupA * r, z: 0)), frame)
            context.fill(
                cupOval(x: x, size: r, frame: frame),
                with: .linearGradient(
                    Gradient(colors: [base.shade(1.08), base.shade(0.62), base.shade(0.30)]),
                    startPoint: top,
                    endPoint: bottom
                )
            )
        }

        // The face towards us.
        if shellFacing {
            drawShellFace(side: side, normal: outward, in: &context, frame: frame)
        } else {
            drawCushionFace(side: side, normal: Point3(x: -outward.x, y: -outward.y, z: -outward.z), in: &context, frame: frame)
        }
    }

    private func drawShellFace(side: Double, normal: Point3, in context: inout GraphicsContext, frame: Frame) {
        let x = side * (cupX + cupT)
        let face = cupOval(x: x, size: 0.82, frame: frame)
        let k = light(normal)
        let bounds = face.boundingRect
        let glint = CGPoint(x: bounds.minX + bounds.width * 0.36, y: bounds.minY + bounds.height * 0.3)
        context.fill(
            face,
            with: .radialGradient(
                Gradient(colors: [colours.shell.shade(k * 1.18 + 0.08), colours.shell.shade(k * 0.78)]),
                center: glint,
                startRadius: 0,
                endRadius: max(bounds.width, bounds.height) * 0.75
            )
        )
        context.stroke(face, with: .color(Color.white.opacity(colours.rim)), lineWidth: 0.8)
        // The slim seam where the shell meets the hinge.
        let seam = cupOval(x: x, size: 0.62, frame: frame)
        context.stroke(seam, with: .color(Color.white.opacity(colours.rim * 0.35)), lineWidth: 0.6)
    }

    private func drawCushionFace(side: Double, normal: Point3, in context: inout GraphicsContext, frame: Frame) {
        let x = side * (cupX - cupT)
        let face = cupOval(x: x, size: 0.86, frame: frame)
        let k = light(normal)
        let bounds = face.boundingRect
        context.fill(
            face,
            with: .radialGradient(
                Gradient(colors: [colours.cushion.shade(k * 1.1), colours.cushion.shade(k * 0.7)]),
                center: CGPoint(x: bounds.midX, y: bounds.midY),
                startRadius: 0,
                endRadius: max(bounds.width, bounds.height) * 0.6
            )
        )
        context.stroke(face, with: .color(Color.white.opacity(colours.rim * 0.8)), lineWidth: 0.8)
        // The opening, with the speaker cloth inside.
        let hole = cupOval(x: x + side * 0.01, size: 0.56, frame: frame)
        context.fill(hole, with: .color(Color(red: 0.07, green: 0.07, blue: 0.08)))
        let cloth = cupOval(x: x + side * 0.02, size: 0.34, frame: frame)
        context.fill(cloth, with: .color(Color(red: 0.13, green: 0.13, blue: 0.14)))
    }

    // MARK: Headband

    private func bandCentre(_ s: Double) -> Point3 {
        Point3(x: -cupX * cos(s), y: bandY + bandH * sin(s), z: 0)
    }

    /// Points away from the middle of the arch.
    private func bandNormal(_ s: Double) -> Point3 {
        let nx = -bandH * cos(s)
        let ny = cupX * sin(s)
        let length = sqrt(nx * nx + ny * ny)
        return Point3(x: nx / length, y: ny / length, z: 0)
    }

    /// The metal sliders near each end are slimmer than the padded band.
    private func isSlider(_ s: Double) -> Bool {
        s < 0.24 || s > .pi - 0.24
    }

    private func bandSection(_ s: Double, slider: Bool) -> (outer: Double, inner: Double, depth: Double) {
        if slider { return (0.018, 0.018, 0.042) }
        let sine = sin(s)
        return (0.034, 0.036 + 0.034 * sine * sine, 0.088)
    }

    private func bandCorner(_ s: Double, offset: Double, z: Double) -> Point3 {
        let c = bandCentre(s)
        let n = bandNormal(s)
        return Point3(x: c.x + n.x * offset, y: c.y + n.y * offset, z: z)
    }

    private func drawBand(_ index: Int, in context: inout GraphicsContext, frame: Frame) {
        let s0 = Double(index) / Double(segments) * .pi
        let s1 = Double(index + 1) / Double(segments) * .pi
        let mid = (s0 + s1) / 2
        let slider = isSlider(mid)
        let section = bandSection(mid, slider: slider)
        let d = section.depth

        let outerA = bandCorner(s0, offset: section.outer, z: d)
        let outerB = bandCorner(s1, offset: section.outer, z: d)
        let outerC = bandCorner(s1, offset: section.outer, z: -d)
        let outerD = bandCorner(s0, offset: section.outer, z: -d)
        let innerA = bandCorner(s0, offset: -section.inner, z: d)
        let innerB = bandCorner(s1, offset: -section.inner, z: d)
        let innerC = bandCorner(s1, offset: -section.inner, z: -d)
        let innerD = bandCorner(s0, offset: -section.inner, z: -d)

        let n = bandNormal(mid)
        let outside = slider ? colours.metal : colours.band
        let inside = slider ? colours.metal : colours.pad
        let sides = slider ? colours.metal : colours.band

        drawFace([outerA, outerB, outerC, outerD], normal: n, colour: outside, in: &context, frame: frame)
        drawFace([innerA, innerB, innerC, innerD], normal: Point3(x: -n.x, y: -n.y, z: 0), colour: inside, in: &context, frame: frame)
        drawFace([outerA, outerB, innerB, innerA], normal: Point3(x: 0, y: 0, z: 1), colour: sides, dim: 0.85, in: &context, frame: frame)
        drawFace([outerD, outerC, innerC, innerD], normal: Point3(x: 0, y: 0, z: -1), colour: sides, dim: 0.85, in: &context, frame: frame)

        // A thin highlight along the band's top edge nearest us, so dark
        // headphones still read against the black notch.
        guard !slider, rotate(n).z > -0.2 else { return }
        let frontFacing = rotate(Point3(x: 0, y: 0, z: 1)).z > 0
        var edge = Path()
        edge.move(to: project(rotate(frontFacing ? outerA : outerD), frame))
        edge.addLine(to: project(rotate(frontFacing ? outerB : outerC), frame))
        context.stroke(edge, with: .color(Color.white.opacity(colours.rim * 0.9)), lineWidth: 0.7)
    }

    /// One flat face of the band, if it faces us.
    private func drawFace(
        _ corners: [Point3],
        normal: Point3,
        colour: RGB,
        dim: Double = 1,
        in context: inout GraphicsContext,
        frame: Frame
    ) {
        let turned = rotate(normal)
        guard turned.z > 0.001 else { return }
        var path = Path()
        for (i, corner) in corners.enumerated() {
            let point = project(rotate(corner), frame)
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        let shade = colour.shade(light(turned) * dim)
        context.fill(path, with: .color(shade))
        // Covers the hairline gaps between neighbouring faces.
        context.stroke(path, with: .color(shade), lineWidth: 0.7)
    }
}
