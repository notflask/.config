
// MARK: - Voice orb (added by dotfiles/macos/tinycast-black.sh)

/// Eases the microphone's levels between its 20 updates a second, so the orb moves fluidly.
@MainActor
final class VoiceOrbMotion {
    private(set) var bands = [Double](repeating: 0, count: 21)
    private(set) var voice = 0.0
    private(set) var size = 0.0
    private(set) var angle = 0.0
    private(set) var flow = 0.0
    private var last: Date?

    func step(to date: Date, levels: [Float], listening: Bool) {
        let dt = min(0.05, max(0, date.timeIntervalSince(last ?? date)))
        last = date
        for index in bands.indices {
            let goal = listening && index < levels.count ? Double(levels[index]) : 0
            bands[index] += (goal - bands[index]) * (1 - exp(-dt * (goal > bands[index] ? 22 : 7)))
        }
        voice = min(1, bands.reduce(0, +) / Double(bands.count) * 1.8)
        size += ((listening ? 1 : 0.2) - size) * (1 - exp(-dt * 9))
        angle += dt * (listening ? 0.45 + 0.9 * voice : 5)
        flow += dt * (1.2 + 3 * voice)
    }
}

/// A turning sphere of fine dots. Each ring answers to one pitch of the voice; while the
/// speech is transcribed it draws together into a small, fast-spinning ball.
struct VoiceOrbView: View {
    static let size = CGSize(width: 240, height: 240)
    private static let radius = 64.0
    let levels: [Float]
    let listening: Bool
    @State private var motion = VoiceOrbMotion()

    /// Evenly spread points on a unit sphere (Fibonacci lattice).
    private static let points: [SIMD3<Double>] = (0..<1500).map { index in
        let y = 1 - 2 * (Double(index) + 0.5) / 1500
        let turn = Double(index) * .pi * (3 - 5.0.squareRoot())
        let ring = (1 - y * y).squareRoot()
        return SIMD3(cos(turn) * ring, y, sin(turn) * ring)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 40)) { timeline in
            let _ = motion.step(to: timeline.date, levels: levels, listening: listening)
            ZStack {
                // A soft dark halo keeps the dots visible on bright windows.
                RadialGradient(
                    stops: [
                        .init(color: .black.opacity(0.9), location: 0),
                        .init(color: .black.opacity(0.8), location: 0.6),
                        .init(color: .clear, location: 1),
                    ], center: .center, startRadius: 0, endRadius: Self.size.width / 2
                )
                .scaleEffect(motion.size)
                if let image = render() { Image(decorative: image, scale: 2) }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    /// Adds every dot as a tiny soft light into one bitmap. Far cheaper than drawing shapes,
    /// and dots that overlap glow brighter.
    private func render() -> CGImage? {
        let width = Int(Self.size.width) * 2
        // White, premultiplied: all four channels of a pixel carry the same value.
        var pixels = Data(count: width * width * 4)
        let voice = motion.voice
        let radius = 2 * Self.radius * motion.size * (1 + 0.22 * voice)
        let middle = Double(width) / 2
        let (sinA, cosA) = (sin(motion.angle), cos(motion.angle))
        let (sinT, cosT) = (sin(0.42), cos(0.42))
        let flow = motion.flow
        let bands = motion.bands
        pixels.withUnsafeMutableBytes { raw in
            let light = raw.bindMemory(to: UInt32.self)
            for point in Self.points {
                let place = (point.y + 1) / 2 * Double(bands.count - 1)
                let lower = min(Int(place), bands.count - 2)
                let band = bands[lower] + (bands[lower + 1] - bands[lower]) * (place - Double(lower))
                // Waves running over the surface, like wind over water.
                let wave =
                    0.6 * sin(point.y * 5 - flow * 1.6 + 1.2 * sin(point.x * 2 + flow * 0.5))
                    + 0.4 * sin(point.x * 4 + point.z * 3 + flow)
                let p = point * (1 + 0.025 * wave + 0.17 * band * wave)
                let x = p.x * cosA + p.z * sinA
                let z = p.z * cosA - p.x * sinA
                let y = p.y * cosT - z * sinT
                let depth = p.y * sinT + z * cosT
                let near = min(1, max(0, (depth + 1.1) / 2.2))
                let perspective = 1 / (1 - depth * 0.18)
                let crest = max(0, wave) * band
                let power = Float(0.07 + 0.6 * near * near + 0.9 * crest + 0.1 * voice)
                let dot = (0.75 + 0.85 * near + 0.5 * crest) * (0.65 + 0.35 * motion.size)
                let (cx, cy) = (middle + x * radius * perspective, middle - y * radius * perspective)
                let spread = Float(1 / (dot * dot))
                let reach = Int((dot * 2.2).rounded(.up))
                let (px, py) = (Int(cx), Int(cy))
                guard px > reach, py > reach, px < width - reach - 1, py < width - reach - 1 else { continue }
                for row in (py - reach)...(py + reach) {
                    for column in (px - reach)...(px + reach) {
                        let dx = Float(Double(column) + 0.5 - cx)
                        let dy = Float(Double(row) + 0.5 - cy)
                        let fall = max(0, 1 - (dx * dx + dy * dy) * spread * 0.25)
                        let before = light[row * width + column] & 0xFF
                        let added = UInt32(min(1, power * fall * fall * fall) * 255)
                        light[row * width + column] = min(255, before + added) * 0x0101_0101
                    }
                }
            }
        }
        guard let provider = CGDataProvider(data: pixels as CFData) else { return nil }
        return CGImage(
            width: width, height: width, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
