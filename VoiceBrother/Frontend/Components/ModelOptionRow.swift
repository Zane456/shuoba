import SwiftUI

/// One selectable line in a recognition-model list: radio, name, what it is good at,
/// and whether it is on this Mac. A download no longer in use can be deleted here.
struct ModelOptionRow: View {
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var configManager: ConfigManager
    @State private var isHovering = false
    @State private var confirmsDelete = false
    /// Redraws the row after a delete.
    @State private var deletions = 0
    let model: ASRModel
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let canDelete = !isInUse && ModelStore.isDownloaded(model)
        HStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Circle()
                        .strokeBorder(isSelected ? theme.accent : theme.textTertiary,
                                      lineWidth: isSelected ? 5 : 1.5)
                        .frame(width: 16, height: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(model.displayName).font(.vbBody).foregroundColor(theme.textPrimary)
                            if model == ModelStore.recommendedHere { Chip(text: "推荐") }
                        }
                        Text(model.summary).font(.vbCaption).foregroundColor(theme.textSecondary)
                    }
                    Spacer(minLength: 12)
                    if !(canDelete && isHovering) {
                        Text(availability).font(.vbCaption).foregroundColor(theme.textTertiary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            if canDelete && isHovering {
                LinkButton("删除") { confirmsDelete = true }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(isHovering ? theme.rowHover : .clear)
        .onHover { isHovering = $0 }
        .contextMenu {
            if canDelete { Button("删除模型文件", role: .destructive) { confirmsDelete = true } }
        }
        .alert("删除「\(model.displayName)」模型？", isPresented: $confirmsDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                try? ModelStore.deleteDownload(model)
                deletions += 1
            }
        } message: {
            Text("将释放约 \(model.estimatedSize)。再次使用时需要重新下载。")
        }
        .id(deletions)
    }

    /// Dictation and recordings each pick their own model.
    private var isInUse: Bool {
        isSelected || configManager.model == model.rawValue || configManager.meetingASRModel == model
    }

    private var availability: String {
        if model.isApple { return model.estimatedSize }
        if ModelStore.isBundled(model) { return "已内置" }
        return ModelStore.isDownloaded(model) ? "已下载" : "需下载 \(model.estimatedSize)"
    }
}
