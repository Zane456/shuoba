import AppKit

/// Keeps the Dock icon dark while the system is dark.
///
/// The bundle icon has a dark version, but macOS only uses it when the user picks
/// a dark icon style in System Settings; with the default style the white tile
/// stays on a dark desktop. A user who did pick a style is left alone.
final class DockIconController {
    private var observation: NSKeyValueObservation?

    init() {
        observation = NSApplication.shared.observe(\.effectiveAppearance, options: [.initial]) { _, _ in
            DispatchQueue.main.async { Self.apply() }
        }
    }

    private static func apply() {
        let followsSystemStyle = UserDefaults.standard.string(forKey: "AppleIconAppearanceTheme") != nil
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        NSApp.applicationIconImage = isDark && !followsSystemStyle ? NSImage(named: "AppIconDark") : nil
    }
}
