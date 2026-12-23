import SwiftUI

/// The app icon inside the app, light or dark to match the theme.
struct AppIconImage: View {
    @EnvironmentObject private var theme: ThemeManager
    let size: CGFloat

    var body: some View {
        Image(theme.isDark ? "AppIconDark" : "AppIconLight")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
