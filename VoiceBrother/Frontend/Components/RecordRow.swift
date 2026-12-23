import SwiftUI

/// One transcription in a list. Actions replace the time on hover and are also
/// in the right-click menu, so keyboard / VoiceOver users can reach them.
struct RecordRow: View {
    @EnvironmentObject private var theme: ThemeManager
    @State private var isHovering = false
    @State private var copied = false

    let text: String
    let time: String
    var detail: String = ""
    var lineLimit: Int? = nil
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Text(text)
                .font(.vbBody)
                .lineSpacing(4)
                .foregroundColor(theme.textPrimary)
                .lineLimit(lineLimit)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            ZStack(alignment: .trailing) {
                Text(time)
                    .font(.vbCaption.monospacedDigit())
                    .foregroundColor(theme.textTertiary)
                    .opacity(isHovering ? 0 : 1)
                HStack(spacing: 4) {
                    iconButton(copied ? "checkmark" : "doc.on.doc", "复制", action: copy)
                    if let onEdit { iconButton("pencil", "修正", action: onEdit) }
                    if let onDelete { iconButton("trash", "删除", action: onDelete) }
                }
                .opacity(isHovering ? 1 : 0)
                .allowsHitTesting(isHovering)
            }
            .frame(minWidth: 84, alignment: .trailing)
            .frame(height: 16)
            .help(detail)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(isHovering ? theme.rowHover : .clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("复制", action: copy)
            if let onEdit { Button("修正", action: onEdit) }
            if let onDelete { Button("删除", role: .destructive, action: onDelete) }
        }
    }

    private func iconButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(theme.textSecondary)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(label)
        .accessibilityLabel(label)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
    }
}

/// Card corners for one row of a lazily-built list, where a single background
/// behind the whole group would defeat laziness.
struct ListCardBackground: ViewModifier {
    @EnvironmentObject private var theme: ThemeManager
    let isFirst: Bool
    let isLast: Bool

    func body(content: Content) -> some View {
        let r = theme.cardBaseCornerRadius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: isFirst ? r : 0, bottomLeadingRadius: isLast ? r : 0,
            bottomTrailingRadius: isLast ? r : 0, topTrailingRadius: isFirst ? r : 0,
            style: .continuous)
        content
            .overlay(alignment: .top) { if !isFirst { RowDivider() } }
            .background(theme.cardOverlayColor)
            .clipShape(shape)
    }
}
