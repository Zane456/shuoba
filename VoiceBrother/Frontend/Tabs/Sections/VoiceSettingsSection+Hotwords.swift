import SwiftUI

extension VoiceSettingsSection {
    // MARK: - Hotwords

    /// Two rows of tags; the rest sits behind 展开全部.
    private static let collapsedHotwordHeight: CGFloat = 60

    var hotwordsGroup: some View {
        SettingsGroup(title: "专有名词") {
            LinkButton(showHotwordField ? "完成" : "添加") { showHotwordField.toggle() }
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                Text("添加人名和术语，提高识别准确率")
                    .font(.vbCaption)
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if showHotwordField {
                    HStack(spacing: 8) {
                        TextField("输入词语，按回车添加", text: $newHotword)
                            .fieldStyle()
                            .onSubmit(addHotword)
                        LinkButton("添加", action: addHotword)
                            .disabled(newHotword.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                let collapsible = hotwordsHeight > Self.collapsedHotwordHeight + 1
                let collapsed = collapsible && !hotwordsExpanded
                FlowLayout(spacing: 8) {
                    ForEach(configManager.hotwords, id: \.self) { word in
                        HotwordTag(word: word) { removeHotword(word) }
                    }
                }
                .background(GeometryReader { geo in
                    Color.clear
                        .onAppear { hotwordsHeight = geo.size.height }
                        .onChange(of: geo.size.height) { _, h in hotwordsHeight = h }
                })
                .frame(height: collapsed ? Self.collapsedHotwordHeight : nil, alignment: .top)
                // The hover cross pokes out of a tag by a few points.
                .padding(5)
                .clipped()
                .padding(-5)
                // Clipping hides the overflow but would still let it take clicks.
                .allowsHitTesting(!collapsed)

                if collapsible {
                    LinkButton(hotwordsExpanded ? "收起" : "展开全部 \(configManager.hotwords.count) 个") {
                        hotwordsExpanded.toggle()
                    }
                }
            }
            .padding(16)
        }
    }
}

/// Word pill; the remove cross only shows on hover.
private struct HotwordTag: View {
    @EnvironmentObject private var theme: ThemeManager
    @State private var isHovering = false
    let word: String
    let onRemove: () -> Void

    var body: some View {
        Text(word)
            .font(.vbCaption)
            .foregroundColor(theme.textPrimary)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.tagBackground))
            .overlay(alignment: .topTrailing) {
                if isHovering {
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(theme.windowBackground, theme.textSecondary)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .offset(x: 4, y: -4)
                    .accessibilityLabel("删除\(word)")
                }
            }
            .onHover { isHovering = $0 }
            .contextMenu { Button("删除", role: .destructive, action: onRemove) }
    }
}
