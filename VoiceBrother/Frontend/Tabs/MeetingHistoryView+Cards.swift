import SwiftUI

extension MeetingHistoryView {
    func dateSectionView(_ group: DateGroup, files: [MarkdownFile]) -> some View {
        SettingsGroup(title: group.title) {
            ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                if index > 0 { RowDivider() }
                MeetingFileRow(
                    file: file,
                    date: formatDate(file.modifiedDate),
                    size: formatFileSize(file.fileSize),
                    processingText: isProcessing(file) ? processingBadgeText : nil
                ) {
                    deleteTarget = file
                    showDeleteConfirm = true
                }
            }
        }
    }

    /// True when `file` is the markdown of the meeting currently being
    /// finalized — i.e. MeetingService is in `.finishing` / `.summarizing`
    /// and its processing file matches this card. Matched by filename
    /// (timestamped, unique per directory) to avoid path-normalization gaps.
    private func isProcessing(_ file: MarkdownFile) -> Bool {
        guard let activePath = meetingService.processingMarkdownPath else { return false }
        switch meetingService.state {
        case .finishing, .summarizing:
            return URL(fileURLWithPath: activePath).lastPathComponent
                == file.url.lastPathComponent
        default:
            return false
        }
    }

    /// Stage-specific badge text. Empty when not processing.
    private var processingBadgeText: String {
        switch meetingService.state {
        case .finishing: return "整理中"
        case .summarizing: return "生成摘要中"
        default: return ""
        }
    }

    @ViewBuilder var emptyState: some View {
        if searchText.isEmpty {
            EmptyHint(icon: "record.circle", title: "暂无录音记录",
                      detail: "同时长按左右 ⌘ 开始录音，结束后自动保存文字")
        } else {
            EmptyHint(icon: "magnifyingglass", title: "未找到「\(searchText)」")
        }
    }
}

/// One saved transcript. Clicking the row opens the document.
private struct MeetingFileRow: View {
    @EnvironmentObject private var theme: ThemeManager
    @State private var isHovering = false
    let file: MeetingHistoryView.MarkdownFile
    let date: String
    let size: String
    let processingText: String?
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(file.title).font(.vbBodyStrong).foregroundColor(theme.textPrimary).lineLimit(1)
                    Text(file.isSummary ? "摘要" : "原文").font(.vbSmall).foregroundColor(theme.textTertiary)
                    if let processingText {
                        ProgressView().controlSize(.mini)
                        Text(processingText).font(.vbSmall).foregroundColor(theme.accent)
                    }
                }
                if !file.preview.isEmpty {
                    Text(file.preview).font(.vbCaption).foregroundColor(theme.textSecondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            ZStack(alignment: .trailing) {
                Text(date)
                    .font(.vbCaption.monospacedDigit())
                    .foregroundColor(theme.textTertiary)
                    .opacity(isHovering ? 0 : 1)
                    .help(size)
                HStack(spacing: 4) {
                    icon("folder", "在 Finder 中显示", reveal)
                    icon("trash", "删除", onDelete)
                }
                .opacity(isHovering ? 1 : 0)
                .allowsHitTesting(isHovering)
            }
            .frame(height: 18)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(isHovering ? theme.rowHover : .clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(perform: open)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
        .help("打开文档")
        .contextMenu {
            Button("打开文档", action: open)
            Button("在 Finder 中显示", action: reveal)
            Button("删除", role: .destructive, action: onDelete)
        }
    }

    private func open() { NSWorkspace.shared.open(file.url) }
    private func reveal() { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 12))
                .foregroundColor(theme.textSecondary)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}
