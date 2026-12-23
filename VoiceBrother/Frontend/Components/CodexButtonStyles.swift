import SwiftUI

/// Primary action — blue fill, white text.
struct CodexPrimaryButtonStyle: ButtonStyle {
    @EnvironmentObject private var theme: ThemeManager
    var minHeight: CGFloat = 32

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.sm)
            .frame(minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: theme.radiusMd, style: .continuous)
                    .fill(buttonFill(configuration: configuration))
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }

    private func buttonFill(configuration: Configuration) -> Color {
        configuration.isPressed ? theme.accentFill.opacity(0.85) : theme.accentFill
    }
}

/// Transparent + hairline border. For 取消 / 设置 / 次要操作.
struct CodexSecondaryButtonStyle: ButtonStyle {
    @EnvironmentObject private var theme: ThemeManager
    var minHeight: CGFloat = 32

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundColor(theme.textPrimary)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.sm)
            .frame(minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: theme.radiusMd, style: .continuous)
                    .fill(configuration.isPressed
                          ? theme.textPrimary.opacity(0.08)
                          : theme.textPrimary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: theme.radiusMd, style: .continuous)
                    .stroke(theme.border, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// Red-outline button for destructive actions (停止录制 / 删除).
struct CodexDestructiveButtonStyle: ButtonStyle {
    @EnvironmentObject private var theme: ThemeManager
    var minHeight: CGFloat = 32

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(theme.destructive)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.sm)
            .frame(minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: theme.radiusMd, style: .continuous)
                    .fill(configuration.isPressed
                          ? theme.destructive.opacity(0.18)
                          : theme.destructive.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: theme.radiusMd, style: .continuous)
                    .stroke(theme.destructive.opacity(0.5), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}
