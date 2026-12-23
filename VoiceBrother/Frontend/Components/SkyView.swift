import SwiftUI

/// The sky behind every page: sun or crescent moon, stars, two ridges. The ridges drift
/// slowly and rise with the voice while recording; a finished sentence sends a ring
/// of light out from the sun or moon.
struct SkyView: View, Animatable {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState
    var isRecording = false
    /// Goes up by one per finished sentence.
    var sentences = 0

    var height = SkyView.fullHeight
    /// 0 on 首页, 1 where a page leaves only a strip of sky: the sun or moon moves up
    /// into the strip instead of being cut by the page. Animates.
    var lift: CGFloat = 0
    /// Rightmost centre in the strip, clear of the switch in the corner of 历史.
    var stripMaxX: CGFloat = .infinity
    var animatableData: CGFloat {
        get { lift }
        set { lift = newValue }
    }

    @State private var motion = Motion()
    @State private var isPulsing = false

    static let fullHeight: CGFloat = 402
    /// Short windows get less sky, so the list below keeps its room.
    static func height(inWindow windowHeight: CGFloat) -> CGFloat {
        min(fullHeight, max(300, windowHeight - 300))
    }

    var body: some View {
        let palette = theme.sky
        // Still while the window is in the background, so it costs nothing there.
        let paused = reduceMotion || (activeState == .inactive && !isRecording && !isPulsing)
        TimelineView(.animation(minimumInterval: isRecording || isPulsing ? 1.0 / 30 : 1.0 / 15, paused: paused)) { timeline in
            Canvas { context, size in
                motion.advance(to: timeline.date, level: isRecording
                    ? Double(RecordingOverlayPanel.shared.streamingState.audioLevel) : 0)
                draw(palette, in: &context, size: size)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
        .onChange(of: sentences) { _, _ in
            motion.startPulse()
            isPulsing = true
        }
        .task(id: sentences) {
            try? await Task.sleep(for: .seconds(Motion.pulseDuration + 0.1))
            if !Task.isCancelled { isPulsing = false }
        }
    }

    private func draw(_ palette: SkyPalette, in context: inout GraphicsContext, size: CGSize) {
        let scale = size.height / Self.fullHeight
        let full = Path(CGRect(origin: .zero, size: size))
        context.fill(full, with: .linearGradient(
            Gradient(stops: palette.sky.enumerated().map {
                // The bright horizon stays low, behind no text.
                .init(color: $1, location: [0, 0.36, 0.68, 0.90][$0])
            }), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        if palette.stars > 0.02 {
            for (i, star) in Self.stars.enumerated() {
                let twinkle = 0.25 + 0.6 * abs(sin(motion.time / 1.5 + Double(i) * 1.7))
                let r = star.radius
                context.fill(Path(ellipseIn: CGRect(x: star.x * size.width - r, y: star.y * scale - r, width: 2 * r, height: 2 * r)),
                             with: .color(.white.opacity(twinkle * palette.stars)))
            }
        }

        let progress = palette.orbProgress
        let home = CGPoint(x: size.width * (0.52 + 0.43 * progress), y: (300 - sin(progress * .pi) * 222) * scale)
        let strip = CGPoint(x: min(home.x, stripMaxX), y: min(home.y, 50))
        let center = CGPoint(x: home.x + (strip.x - home.x) * lift, y: home.y + (strip.y - home.y) * lift)
        let radius: CGFloat = palette.isDaytime ? 25 - 9 * lift : 19  // smaller sun, or the strip cuts its halo
        let disc = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
        if palette.isDaytime {
            let glow = radius * (1.4 + 0.12 * sin(motion.time / 1.4))
            context.fill(Path(ellipseIn: disc.insetBy(dx: -glow, dy: -glow)), with: .color(palette.orb.opacity(0.13)))
            context.fill(Path(ellipseIn: disc), with: .color(palette.orb))
        } else {
            // A bare crescent: any glow makes it read as a sun.
            let bite = Path(ellipseIn: disc.offsetBy(dx: radius * 0.62, dy: -radius * 0.34))
            context.fill(Path(ellipseIn: disc).subtracting(bite), with: .color(palette.orb))
        }

        if let pulse = motion.pulse {
            let r = radius * (1 + 6 * (1 - pow(1 - pulse, 3)))
            context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                           with: .color(palette.orb.opacity(0.7 * (1 - pulse))), lineWidth: 2)
        }

        context.fill(ridge(seed: 1.3 + motion.phase, base: 326 * scale, height: 46 * scale, size: size), with: .color(palette.farRidge))
        context.fill(ridge(seed: 3.1 + motion.phase * 1.4, base: 340 * scale, height: 30 * scale, size: size), with: .color(palette.nearRidge))
    }

    private func ridge(seed: Double, base: CGFloat, height: CGFloat, size: CGSize) -> Path {
        let steps = 30
        let swell = 1 + motion.level * 0.9
        let points = (-1...(steps + 1)).map { i -> CGPoint in
            let u = Double(i) / Double(steps)
            let y = 0.5 + 0.34 * sin(u * 9.2 + seed) + 0.2 * sin(u * 21 + seed * 2.1) + 0.12 * sin(u * 37 + seed * 5)
            return CGPoint(x: u * size.width, y: base - height * y * swell)
        }
        var path = Path()
        path.move(to: points[0])
        for (a, b) in zip(points, points.dropFirst()) {
            path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
        }
        path.addLine(to: CGPoint(x: size.width + 60, y: size.height))
        path.addLine(to: CGPoint(x: -60, y: size.height))
        path.closeSubpath()
        return path
    }

    /// Fixed positions, thinned out where the greeting sits.
    private static let stars: [(x: Double, y: Double, radius: Double)] = (0..<46).map { i in
        func noise(_ n: Int) -> Double { let v = sin(Double(n) * 127.1) * 43758.5; return v - v.rounded(.down) }
        let x = noise(i), y = noise(i + 80) * 210
        return (x, x < 0.55 && y > 44 ? y * 0.22 : y, 0.6 + noise(i + 9) * 0.9)
    }

    /// Animation state that must survive redraws without causing them.
    private final class Motion {
        private(set) var time = 0.0
        private(set) var phase = 0.0
        private(set) var level = 0.0
        private var last: Date?
        private var pulseStart: Double?
        static let pulseDuration = 1.4

        func startPulse() { pulseStart = time }

        /// 0...1 while the ring is on its way.
        var pulse: Double? {
            guard let start = pulseStart, time - start < Self.pulseDuration else { return nil }
            return (time - start) / Self.pulseDuration
        }

        func advance(to date: Date, level target: Double) {
            let dt = min(max(last.map { date.timeIntervalSince($0) } ?? 0, 0), 0.1)
            last = date
            time += dt
            level += (target - level) * min(1, dt / 0.12)
            phase += dt * (0.12 + level * 1.6)
        }
    }
}
