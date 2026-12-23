import SwiftUI

// MARK: - Meeting History View

struct MeetingHistoryView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var meetingService: MeetingService
    let savePath: String

    @State var files: [MarkdownFile] = []
    @State var searchText = ""
    @State var deleteTarget: MarkdownFile?
    @State var showDeleteConfirm = false
    @State var refreshTimer: Timer?

    struct MarkdownFile: Identifiable {
        let url: URL
        /// Stable across rescans, or every refresh rebuilds the rows and drops hover.
        var id: URL { url }
        let name: String
        let modifiedDate: Date
        let fileSize: Int64
        let preview: String

        var isSummary: Bool { name.hasSuffix("_摘要") }

        /// File name without the `_2026-09-04_17-00-20_摘要` tail — the row shows both.
        var title: String {
            name.replacingOccurrences(of: #"(_\d{4}-\d{2}-\d{2}_\d{2}-\d{2}(-\d{2})?)?(_摘要)?$"#,
                                      with: "", options: .regularExpression)
        }
    }

    private var filtered: [MarkdownFile] {
        if searchText.isEmpty { return files }
        return files.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
            || $0.preview.localizedCaseInsensitiveContains(searchText)
        }
    }

    enum DateGroup: CaseIterable {
        case today, yesterday, thisWeek, earlier
        var title: String {
            switch self {
            case .today: return "今天"
            case .yesterday: return "昨天"
            case .thisWeek: return "本周"
            case .earlier: return "更早"
            }
        }
    }

    private func dateGroup(for date: Date) -> DateGroup {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return .today }
        if cal.isDateInYesterday(date) { return .yesterday }
        if let weekAgo = cal.date(byAdding: .day, value: -7, to: Date()), date > weekAgo { return .thisWeek }
        return .earlier
    }

    private var groupedFiles: [(DateGroup, [MarkdownFile])] {
        let grouped = Dictionary(grouping: filtered) { dateGroup(for: $0.modifiedDate) }
        return DateGroup.allCases.compactMap { group in
            guard let files = grouped[group], !files.isEmpty else { return nil }
            return (group, files)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchField(prompt: "搜索录音记录", text: $searchText)
                .pageColumn()
                .padding(.top, 24)
                .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if filtered.isEmpty {
                        emptyState.frame(maxWidth: .infinity).padding(.top, 80)
                    }
                    ForEach(groupedFiles, id: \.0) { group, groupFiles in
                        dateSectionView(group, files: groupFiles)
                    }
                }
                .pageColumn()
                .padding(.bottom, PageMetrics.bottom)
                .installOverlayScroller()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            pruneOldFiles()
            scanFiles()
            startRefreshTimer()
        }
        .onDisappear {
            refreshTimer?.invalidate()
            refreshTimer = nil
        }
        .onChange(of: savePath) { _, _ in scanFiles() }
        .onReceive(NotificationCenter.default.publisher(for: .meetingFilesDidChange)) { _ in
            scanFiles()
        }
        .alert("确认删除", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) { deleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = deleteTarget {
                    deleteFile(target)
                    deleteTarget = nil
                }
            }
        } message: {
            if let target = deleteTarget { Text("将把「\(target.name)」移到废纸篓，对应的录音和录屏文件会保留。") }
        }
    }
}
