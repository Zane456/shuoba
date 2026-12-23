import SwiftUI
import AppKit
import Combine

// MARK: - CardDepth (legacy; Codex is always flat)

enum CardDepth: Int, CaseIterable, Identifiable {
    case flat = 0

    var id: Int { rawValue }
    var displayName: String { "扁平" }
    var shadowRadius: CGFloat { 0 }
    var shadowOpacity: Double { 0 }
    var borderScale: Double { 1 }
}

// MARK: - ThemeManager

final class ThemeManager: ObservableObject {

    @Published var cardDepth: CardDepth = .flat {
        didSet { UserDefaults.standard.set(cardDepth.rawValue, forKey: "cardDepth") }
    }

    /// Whether the sky is dark enough for white text. Decided by the time of day alone,
    /// never by the system appearance.
    @Published private(set) var isDark: Bool

    /// The sky right now. Colours the sidebar, page headers and the recording overlay.
    @Published private(set) var sky: SkyPalette

    private var skyTimer: Timer?

    init() {
        let sky = SkyPalette()
        self.sky = sky
        self.isDark = sky.hasLightInk
        self.cardDepth = .flat
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.refreshSky() }
        timer.tolerance = 15
        RunLoop.main.add(timer, forMode: .common)
        skyTimer = timer
    }

    private func refreshSky() {
        sky = SkyPalette()
        if sky.hasLightInk != isDark { isDark = sky.hasLightInk }
    }

    deinit {
        skyTimer?.invalidate()
    }

    // MARK: - Base scale

    private func gray0()    -> Color { Color(hex: "FFFFFF") }
    private func gray300()  -> Color { Color(hex: "AFAFAF") }
    private func night()    -> Color { Color(hex: "0F1428") }
    private func mist()     -> Color { Color(hex: "F6F7F9") }

    private func blue300()  -> Color { Color(hex: "5EA2FF") }
    private func blue500()  -> Color { Color(hex: "2A6FD0") }

    // MARK: - Surfaces

    var windowBackground: Color   { isDark ? night() : mist() }
    var contentBackground: Color  { isDark ? night() : mist() }
    var surfaceBackground: Color  { isDark ? Color(hex: "191F33") : gray0() }   // cards
    var inputBackground: Color    { isDark ? night() : mist() }   // fields sit inside cards
    var tagBackground: Color      { isDark ? Color(white: 1, opacity: 0.07) : Color(white: 0, opacity: 0.05) }
    var rowHover: Color           { foreground(opacity: 0.035) }

    // MARK: - Borders

    /// Default hairline — 8% of the foreground color.
    var border: Color       { foreground(opacity: 0.08) }
    var borderLight: Color  { foreground(opacity: 0.04) }
    var borderHeavy: Color  { foreground(opacity: isDark ? 0.16 : 0.12) }
    var cardBorderColor: Color { border }

    // MARK: - Text

    var textPrimary: Color   { isDark ? Color(hex: "EEF2F8") : Color(hex: "17202B") }
    var textSecondary: Color { textPrimary.opacity(0.70) }
    var textTertiary: Color  { textPrimary.opacity(isDark ? 0.50 : 0.64) }
    var textPlaceholder: Color { gray300() }

    // MARK: - Accent

    /// Brand blue: selection, links, "on" switches, primary buttons. Light mode
    /// needs the darker step to stay readable on white.
    var accent: Color          { isDark ? blue300() : blue500() }
    var accentSecondary: Color { accent }
    /// Behind white text; the dark-mode accent is too light for that.
    var accentFill: Color      { isDark ? Color(hex: "2F6FD6") : accent }

    // MARK: - On the sky

    /// Selected page, key names: a lighter patch of the same sky.
    var skyHighlight: Color { Color.white.opacity(sky.hasLightInk ? 0.14 : 0.45) }

    // MARK: - Semantic

    // Palette is restricted to blue / black / white / gray. Status is conveyed
    // by icon + copy, not hue — so warning & destructive both resolve to the
    // foreground color, and success reuses the brand blue.
    var warning: Color            { textPrimary }
    var warningBackground: Color  { warning.opacity(0.10) }
    var warningBorder: Color      { warning.opacity(0.25) }

    var destructive: Color           { textPrimary }
    var destructiveBackground: Color { destructive.opacity(0.10) }
    /// Inline error / "this won't work" notes.
    var stop: Color                  { statusFail }

    var success: Color           { accent }
    var successBackground: Color { success.opacity(0.10) }

    // Connection-status semantics. `statusOK` (已就绪 / 连接成功) reuses the
    // brand blue so the palette stays calm — it's told apart from 连接中 / 已启用
    // by copy, not hue. `statusFail` (连接失败) is the lone exception: an error
    // must be unmissable. Used by every switch-plus-connection status dot
    // (voice/meeting LLM, cloud/local ASR); the menu-bar LLM row can't see
    // `ThemeManager` and hard-codes the same blue/red scheme itself.
    var statusOK: Color   { accent }
    var statusFail: Color { isDark ? .red : Color(hex: "D62F26") }

    var learningOrange: Color     { warning }
    var learningBackground: Color { warning.opacity(0.10) }
    var learningBorder: Color     { warning.opacity(0.25) }

    // Provenance badges — Codex pattern: distinguish via icon, not colour.
    var cloudBadge: Color { textTertiary }
    var localBadge: Color { textTertiary }

    // MARK: - Card surface (for glassCard())

    /// Cards separate from the window by fill alone — no border.
    var cardOverlayColor: Color   { isDark ? Color(hex: "191F33") : gray0() }
    var cardFillOpacity: Double   { 1.0 }
    var cardMaterial: Material    { .regularMaterial }  // unused; kept for API compat
    var cardBaseCornerRadius: CGFloat { 14 }
    var cardBorderWidth: CGFloat  { 1.0 }
    var cardShadowRadius: CGFloat { 0 }
    var cardShadowOpacity: Double { 0 }

    // MARK: - Toggle

    /// Off-state track — muted gray that reads in both light & dark.
    var toggleInactive: Color { textPrimary.opacity(0.20) }
    /// On-state track. Must be blue: a black track reads as "off" in dark mode.
    var toggleActive: Color   { accent }

    // MARK: - Waveform (recording overlay)

    var waveformColor: Color     { accent }
    var waveformColorLow: Color  { accent.opacity(0.35) }
    var waveformColorHigh: Color { accent }

    var bodyWeight: Font.Weight { .regular }

    // MARK: - Radius scale

    let radius2xs: CGFloat = 2
    let radiusXs:  CGFloat = 4
    let radiusSm:  CGFloat = 6
    let radiusMd:  CGFloat = 8
    let radiusLg:  CGFloat = 10
    let radiusXl:  CGFloat = 12
    let radius2xl: CGFloat = 16
    let radius3xl: CGFloat = 20

    // MARK: - Motion

    let durationBasic: Double   = 0.15
    let durationRelaxed: Double = 0.30

    /// Codex's signature ease-out — cubic-bezier(.19, 1, .22, 1).
    /// Use for entering states, hover-in, dropdown reveal.
    var easeEnter: Animation {
        .timingCurve(0.19, 1.0, 0.22, 1.0, duration: durationBasic)
    }

    /// Snappier exit curve — cubic-bezier(.65, 0, .4, 1).
    var easeExitSnappy: Animation {
        .timingCurve(0.65, 0.0, 0.4, 1.0, duration: durationBasic)
    }

    // MARK: - Picker swatch (kept for API compatibility)

    var pickerSwatch: Color   { surfaceBackground }
    var previewColors: [Color] { [surfaceBackground, accent] }

    enum PickerPreviewStyle { case sharpSquare }
    var pickerPreviewStyle: PickerPreviewStyle { .sharpSquare }
    var pickerDots: [Color] { [accent] }

    // MARK: - Helpers

    /// Foreground color at a given opacity — used for borders and overlays so
    /// the same token works in light & dark without hardcoding white/black.
    private func foreground(opacity: Double) -> Color {
        textPrimary.opacity(opacity)
    }
}
