import SwiftUI

struct SearchField: View {
    @EnvironmentObject private var theme: ThemeManager
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundColor(theme.textTertiary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.vbBody)
                .foregroundColor(theme.textPrimary)
                .onExitCommand { text = "" }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundColor(theme.textTertiary)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("清除")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.tagBackground))
    }
}

/// Icon + two lines, for empty lists.
struct EmptyHint: View {
    @EnvironmentObject private var theme: ThemeManager
    let icon: String
    let title: String
    var detail: String = ""

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .light))
                .foregroundColor(theme.textTertiary)
                .padding(.bottom, 4)
            Text(title).font(.vbBodyStrong).foregroundColor(theme.textPrimary)
            if !detail.isEmpty {
                Text(detail)
                    .font(.vbCaption)
                    .foregroundColor(theme.textTertiary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}
