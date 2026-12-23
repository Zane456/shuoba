import SwiftUI

/// One selectable line in a recognition-model list: radio, name, what it is
/// good at, download size. Voice input and 声音录制 share it.
struct ModelOptionRow: View {
    @EnvironmentObject private var theme: ThemeManager
    @State private var isHovering = false
    let model: ASRModel
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Circle()
                    .strokeBorder(isSelected ? theme.accent : theme.textTertiary,
                                  lineWidth: isSelected ? 5 : 1.5)
                    .frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.displayName).font(.vbBody).foregroundColor(theme.textPrimary)
                    Text(model.summary).font(.vbCaption).foregroundColor(theme.textSecondary)
                }
                Spacer(minLength: 12)
                Text(model.estimatedSize).font(.vbCaption).foregroundColor(theme.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(isHovering ? theme.rowHover : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
