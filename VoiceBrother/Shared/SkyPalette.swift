import SwiftUI

/// Colours of the sky at one moment. Interpolated between fixed times of day, so it
/// moves all day long.
struct SkyPalette: Equatable {
    /// Zenith to horizon.
    let sky: [Color]
    let farRidge: Color
    let nearRidge: Color
    let orb: Color
    /// Text on the sky and on the near ridge.
    let ink: Color
    let ridgeInk: Color
    /// Also turns the whole app dark, see `ThemeManager.isDark`.
    let hasLightInk: Bool
    /// 0...1
    let stars: Double
    let hour: Double

    init(date: Date = Date()) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        self.init(hour: Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
    }

    init(hour: Double) {
        let frames = Self.frames
        let next = frames.firstIndex { $0.hour >= hour } ?? frames.count - 1
        let b = frames[max(next, 1)], a = frames[max(next, 1) - 1]
        let k = min(max((hour - a.hour) / (b.hour - a.hour), 0), 1)
        let tones = zip(a.tones, b.tones).map { $0 + ($1 - $0) * k }
        self.hour = hour
        sky = tones[0..<4].map(\.color)
        farRidge = tones[4].color
        nearRidge = tones[5].color
        orb = tones[6].color
        hasLightInk = Self.prefersLightInk(over: (tones[0] + tones[1]) / 2)
        ink = hasLightInk ? Self.lightInk.color : Self.navyInk.color
        ridgeInk = Self.prefersLightInk(over: tones[5]) ? Self.lightInk.color : Self.navyInk.color
        stars = a.stars + (b.stars - a.stars) * k
    }

    var greeting: String {
        switch hour {
        case ..<5: return "夜深了"
        case ..<11: return "早上好"
        case ..<13: return "中午好"
        case ..<17.3: return "下午好"
        case ..<19.5: return "傍晚好"
        case ..<23: return "晚上好"
        default: return "夜深了"
        }
    }

    private static let sunrise = 5.7, sunset = 19.0
    var isDaytime: Bool { hour > Self.sunrise && hour < Self.sunset }

    /// Sun by day, moon by night: 0 rising, 1 setting.
    var orbProgress: Double {
        if isDaytime { return (hour - Self.sunrise) / (Self.sunset - Self.sunrise) }
        let night = 24 - Self.sunset + Self.sunrise
        return (hour - Self.sunset + 24).truncatingRemainder(dividingBy: 24) / night
    }

    // MARK: - Data

    private typealias RGB = SIMD3<Double>

    private struct Frame {
        let hour: Double
        let tones: [RGB]  // sky ×4, far ridge, near ridge, orb
        let stars: Double

        init(_ hour: Double, _ hex: [Int], stars: Double = 0) {
            self.hour = hour
            self.stars = stars
            tones = hex.map { RGB(Double($0 >> 16 & 0xFF), Double($0 >> 8 & 0xFF), Double($0 & 0xFF)) / 255 }
        }
    }

    private static let midnight = [0x0A1024, 0x15224A, 0x2F4673, 0x6D7597, 0x1D2B52, 0x152041, 0xF4EFDC]
    private static let beforeDawn = Frame(4.6, [0x0F1836, 0x25336A, 0x574C86, 0xC98A92, 0x313468, 0x1D2450, 0xF4EFDC], stars: 0.6)
    private static let evening = [
        Frame(18.3, [0x1F2A52, 0x45406E, 0x93566C, 0xF2A766, 0x4C3A5C, 0x2F2844, 0xFFE3B5], stars: 0.1),
        Frame(20.3, [0x0D1530, 0x1F2C58, 0x46497A, 0x8A6F8D, 0x2A2F5A, 0x1A2147, 0xF4EFDC], stars: 0.8),
        Frame(24, midnight, stars: 1),
    ]
    private static let frames = [
        Frame(0, midnight, stars: 1), beforeDawn,
        // Text turns from white to navy here and back at 17.0: the frames on both sides
        // keep the in-between, where neither reads well, down to minutes.
        Frame(5.6, [0x172248, 0x34407A, 0x6B5A8C, 0xD9908A, 0x3A3A6A, 0x232A50, 0xFFE9CF], stars: 0.2),
        Frame(6.1, [0x8DB4DF, 0xC0D2EA, 0xF4D6CC, 0xFCC19C, 0xABB1CE, 0x8F9ABD, 0xFFF3DF]),
        Frame(6.6, [0x7FA9D6, 0xB9CFE4, 0xF3D9C6, 0xFBC7A0, 0xA9B4CB, 0x8D9FBD, 0xFFF3DF]),
        Frame(9.5, [0x69A9E8, 0x9AC8F0, 0xCBE3F5, 0xEEF3F5, 0xA8C8E3, 0x8AB3D8, 0xFFFBEA]),
        Frame(15.5, [0x5FA3E6, 0x8FC1EF, 0xC3DEF4, 0xE8F1F7, 0xA5C6E2, 0x86B0D6, 0xFFFBEA]),
        Frame(16.7, [0x6FA8E4, 0xA6C9EE, 0xE3DCD8, 0xFBDAAC, 0xAFB9D6, 0x93A0C4, 0xFFF0CE]),
        Frame(17.15, [0x2C4272, 0x4E5688, 0x9C6474, 0xF4AE6C, 0x62496A, 0x403358, 0xFFE7BC]),
    ] + evening
    private static let lightInk = RGB(0.945, 0.957, 1), navyInk = RGB(0.043, 0.129, 0.239)

    /// Whether near-white stands out more than navy.
    private static func prefersLightInk(over tone: RGB) -> Bool {
        func luminance(_ c: RGB) -> Double {
            func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(c.x) + 0.7152 * linear(c.y) + 0.0722 * linear(c.z)
        }
        let l = luminance(tone)
        return (luminance(lightInk) + 0.05) / (l + 0.05) >= (l + 0.05) / (luminance(navyInk) + 0.05)
    }
}

private extension SIMD3<Double> {
    var color: Color { Color(red: x, green: y, blue: z) }
}
