import Accelerate
import Foundation

/// Mixes the two meeting streams — system audio (the other side) and the microphone —
/// into one 16 kHz track. Fed every loop tick with whatever arrived since the last one.
///
/// - The streams come in chunks of different sizes. What has no counterpart yet waits
///   for the next tick; padding it with silence punched holes into words.
/// - Levels are evened out slowly, so background noise is not blown up to speech level
///   whenever one side pauses.
/// - Without headphones the mic also hears the other side from the speakers. Mixed in,
///   that delayed copy makes the ASR loop and drop sentences, so the mic is muted while
///   it carries mostly that.
struct MeetingMixer {
    private static let rate = 16_000
    /// A stream this far behind has stopped (or was never there): stop waiting for it.
    private static let maxWait = rate / 2
    /// How far back the speakers' sound may be when it reaches the mic stream.
    private static let echoReach = rate / 2
    /// Share of mic energy explained by system audio above which the mic is muted.
    static var echoThreshold: Float = 0.5

    private var decimator = Decimator()
    private var mic: [Float] = []
    private var system: [Float] = []
    /// System audio just before `system`, for the echo search.
    private var pastSystem = [Float](repeating: 0, count: echoReach)
    private var micLevel = LevelFollower()
    private var systemLevel = LevelFollower()
    private var micGain: Float = 1
    /// Ticks in which the mic was muted, for the log.
    private(set) var mutedTicks = 0

    /// `mic` at 16 kHz, `system` at 48 kHz. `flush` drains what is still waiting.
    mutating func mix(mic newMic: [[Float]], system newSystem: [[Float]], flush: Bool = false) -> [Float] {
        for chunk in newMic { mic += chunk }
        system += decimator.process(newSystem.flatMap { $0 })

        let longest = max(mic.count, system.count)
        var count = min(mic.count, system.count)
        if flush || longest - count > Self.maxWait { count = longest }
        guard count > 0 else { return [] }

        let echo = echoShare(count: count)
        var micPart = Self.take(count, from: &mic)
        var output = Self.take(count, from: &system)
        pastSystem = Array((pastSystem + output).suffix(Self.echoReach))

        // Gains come from the level before muting, so a faded remainder is not boosted.
        let micScale = micLevel.gain(for: micPart)
        var systemScale = systemLevel.gain(for: output)
        let target: Float = echo > Self.echoThreshold ? 0 : 1
        if target == 0 { mutedTicks += 1 }
        let ramp = min(count, Self.rate / 50)
        for i in 0..<ramp { micPart[i] *= micGain + (target - micGain) * Float(i) / Float(ramp) }
        if target == 0 { for i in ramp..<count { micPart[i] = 0 } }
        micGain = target

        vDSP_vsmul(output, 1, &systemScale, &output, 1, vDSP_Length(count))
        var scale = micScale
        vDSP_vsma(micPart, 1, &scale, output, 1, &output, 1, vDSP_Length(count))
        return output
    }

    /// First `count` samples, padded with silence if the stream has fewer.
    private static func take(_ count: Int, from stream: inout [Float]) -> [Float] {
        let taken = Array(stream.prefix(count))
        stream.removeFirst(taken.count)
        return taken + [Float](repeating: 0, count: count - taken.count)
    }

    // MARK: - Echo

    /// 0...1: how much of the next `count` mic samples is system audio heard again.
    private func echoShare(count: Int) -> Float {
        guard count >= 4_096, mic.count >= count else { return 0 }
        let voice = Array(mic.prefix(count))
        // The mic can also run ahead of the system stream: leave room after the end.
        let slack = Self.rate / 5
        var reference = pastSystem + system.prefix(count + slack)
        reference += [Float](repeating: 0, count: max(0, pastSystem.count + count + slack - reference.count))
        guard vDSP.rootMeanSquare(reference) > 1e-4, vDSP.rootMeanSquare(voice) > 1e-5 else { return 0 }

        // Delay, found on 4 kHz versions of both.
        let step = 4
        let a = Self.shrink(voice, by: step), b = Self.shrink(reference, by: step)
        guard b.count >= a.count else { return 0 }
        let lags = b.count - a.count + 1
        var correlation = [Float](repeating: 0, count: lags)
        vDSP_conv(b, 1, a, 1, &correlation, 1, vDSP_Length(lags), vDSP_Length(a.count))
        var energy = b.prefix(a.count).reduce(Float(0)) { $0 + $1 * $1 }
        let floor = vDSP.meanSquare(b) * Float(a.count) * 0.05
        var best = (lag: 0, score: Float(0))
        for lag in 0..<lags {
            let score = correlation[lag] * correlation[lag] / max(energy, floor)
            if score > best.score { best = (lag, score) }
            if lag + a.count < b.count { energy += b[lag + a.count] * b[lag + a.count] - b[lag] * b[lag] }
        }
        let start = min(best.lag * step, reference.count - count)
        return Self.coherentShare(of: voice, with: Array(reference[start..<start + count]))
    }

    private static func shrink(_ x: [Float], by step: Int) -> [Float] {
        let filter = [Float](repeating: 1 / Float(step), count: step)
        let count = max(0, (x.count - step) / step + 1)
        var out = [Float](repeating: 0, count: count)
        vDSP_desamp(x, vDSP_Stride(step), filter, &out, vDSP_Length(count), vDSP_Length(step))
        return out
    }

    private static let frame = 1_024
    private static let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: frame, isHalfWindow: false)
    private static let dft = try! vDSP.DiscreteFourierTransform(
        count: frame, direction: .forward, transformType: .complexComplex, ofType: Float.self)

    /// Energy share of `x` that is a filtered copy of `y` (room and speaker included):
    /// magnitude-squared coherence weighted by the power of `x`, 100 Hz – 4 kHz.
    private static func coherentShare(of x: [Float], with y: [Float]) -> Float {
        let bins = 6..<256
        var xx = [Float](repeating: 0, count: 256), yy = xx, re = xx, im = xx
        let zero = [Float](repeating: 0, count: frame)
        for start in stride(from: 0, through: x.count - frame, by: frame / 4) {
            let fx = dft.transform(real: vDSP.multiply(x[start..<start + frame], window), imaginary: zero)
            let fy = dft.transform(real: vDSP.multiply(y[start..<start + frame], window), imaginary: zero)
            for k in bins {
                let (a, b, c, d) = (fx.real[k], fx.imaginary[k], fy.real[k], fy.imaginary[k])
                xx[k] += a * a + b * b
                yy[k] += c * c + d * d
                re[k] += a * c + b * d
                im[k] += b * c - a * d
            }
        }
        var shared: Float = 0, total: Float = 0
        for k in bins {
            total += xx[k]
            if yy[k] > 0 { shared += (re[k] * re[k] + im[k] * im[k]) / yy[k] }
        }
        return total > 0 ? shared / total : 0
    }

    // MARK: - Level

    /// Gain that brings speech to a common level. Follows a louder signal at once and a
    /// quieter one slowly, so a pause keeps the gain of the speech before it.
    private struct LevelFollower {
        private var level: Float = 0
        private static let target: Float = 0.05
        /// Quietest raw speech seen from the built-in mic is around 0.0015 RMS.
        private static let quietest: Float = 0.0012

        mutating func gain(for samples: [Float]) -> Float {
            let decay = pow(Float(0.97), Float(samples.count) / 8_000)
            level = max(vDSP.rootMeanSquare(samples), level * decay, Self.quietest)
            return Self.target / level * 0.5
        }
    }

    // MARK: - 48 → 16 kHz

    /// Low-pass and keep every third sample, continuous across calls.
    private struct Decimator {
        private static let taps: [Float] = {
            let n = 48, cutoff: Float = 7_200 / 48_000
            let raw = (0..<n).map { i -> Float in
                let t = Float(i) - Float(n - 1) / 2
                let sinc = sin(2 * .pi * cutoff * t) / (.pi * t)
                return sinc * (0.54 - 0.46 * cos(2 * .pi * Float(i) / Float(n - 1)))
            }
            let sum = raw.reduce(0, +)
            return raw.map { $0 / sum }
        }()
        private var rest: [Float] = []

        mutating func process(_ input: [Float]) -> [Float] {
            rest += input
            let taps = Self.taps
            guard rest.count >= taps.count else { return [] }
            let count = (rest.count - taps.count) / 3 + 1
            var out = [Float](repeating: 0, count: count)
            vDSP_desamp(rest, 3, taps, &out, vDSP_Length(count), vDSP_Length(taps.count))
            rest.removeFirst(count * 3)
            return out
        }
    }
}
