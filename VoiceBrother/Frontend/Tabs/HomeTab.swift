import SwiftUI

/// Launch page: can I talk right now, what did I say recently, is anything wrong.
struct HomeTab: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var permissionManager: PermissionManager
    @EnvironmentObject private var voiceService: VoiceService
    @EnvironmentObject private var theme: ThemeManager

    var skyHeight: CGFloat
    var onNavigate: (AppTab) -> Void

    private let historyStore = HistoryStore()
    @State private var today: HistoryStore.Statistics?
    @State private var recent: [TranscriptionRecord] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                hero.padding(.top, 60)
                Spacer(minLength: 0)
                todayLine.padding(.bottom, 20)
            }
            .pageColumn()
            .frame(height: skyHeight)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    recentGroup
                }
                .pageColumn()
                .padding(.top, 24)
                .padding(.bottom, PageMetrics.bottom)
                .installOverlayScroller()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await reload() }
        .onReceive(NotificationCenter.default.publisher(for: .historyStoreDidChange)) { _ in
            Task { await reload() }
        }
        // Or yesterday's count stays up, labelled 今日.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .receive(on: DispatchQueue.main)) { _ in
            Task { await reload() }
        }
    }

    private func reload() async {
        let stats = await historyStore.getStatistics(since: Calendar.current.startOfDay(for: Date()))
        let latest = await historyStore.fetchAll(limit: 5)
        // Nothing to animate from on the first load.
        withAnimation(today == nil ? nil : .spring(duration: 0.45, bounce: 0.15)) {
            today = stats
            recent = latest
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(headline)
                .font(.vbSong(46))
                .foregroundColor(theme.sky.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: headline)
            subtitle
                .font(.vbBody)
                .foregroundColor(theme.sky.ink.opacity(0.88))
            if voiceService.state.isIdle {
                Button(!voiceService.startsWithoutDownload ? "下载模型" : isProblem ? "重试" : "开启听写") { voiceService.start() }
                    .buttonStyle(CodexPrimaryButtonStyle())
                    .disabled(!permissionManager.status.voiceReady)
                    .padding(.top, 4)
            } else if voiceService.state == .downloading, !voiceService.startsWithoutDownload {
                Button("取消下载") { voiceService.stop() }
                    .buttonStyle(CodexPrimaryButtonStyle())
                    .padding(.top, 4)
            }
        }
    }

    private var isProblem: Bool {
        if case .error = voiceService.state { return true }
        return false
    }

    private var headline: String {
        switch voiceService.state {
        case .ready: return theme.sky.greeting
        case .recording: return "正在聆听"
        case .transcribing: return "正在识别"
        case .loading: return "正在加载模型"
        case .downloading:
            guard let p = voiceService.downloadProgress else { return "正在下载模型" }
            return "正在下载模型 \(p.percentageText)"
        case .stopped: return "听写已关闭"
        case .error: return voiceService.startsWithoutDownload ? "听写出错" : "缺少识别模型"
        }
    }

    @ViewBuilder private var subtitle: some View {
        if case .error(let message) = voiceService.state {
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ViewThatFits(in: .horizontal) {
                holdHint("说话，松开后自动输入")
                holdHint("说话")
            }
        }
    }

    private func holdHint(_ tail: String) -> some View {
        HStack(spacing: 6) {
            Text("按住")
            Text(TriggerKey(rawValue: configManager.triggerKey)?.displayName ?? "听写键")
                .fontWeight(.semibold)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background {
                    // Goes down with the real key.
                    let isDown = voiceService.state == .recording
                    let cap = RoundedRectangle(cornerRadius: 7, style: .continuous)
                    cap.fill(theme.skyHighlight)
                        .background(cap.offset(y: isDown ? 0 : 3).subtracting(cap).fill(theme.sky.ink.opacity(0.4)))
                        .shadow(color: theme.sky.orb.opacity(isDown ? 0.9 : 0), radius: 10)
                }
                .offset(y: voiceService.state == .recording ? 3 : 0)
                .animation(.spring(duration: 0.2, bounce: 0.35), value: voiceService.state == .recording)
            Text(tail)
        }
        .lineLimit(1)
        .fixedSize()
    }

    // MARK: - Today

    /// Empty until something has been said today.
    @ViewBuilder private var todayLine: some View {
        if let count = today?.totalCharacters, count > 0 {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("今日")
                Text(count.formatted())
                    .font(.vbNumber(32))
                    .contentTransition(.numericText(value: Double(count)))
                Text("字")
            }
            .font(.vbSong(17))
            .foregroundColor(theme.sky.ridgeInk)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Recent

    private var recentGroup: some View {
        SettingsGroup(title: "最近听写") {
            if !recent.isEmpty { LinkButton("全部") { onNavigate(.history) } }
        } content: {
            if recent.isEmpty {
                Text("点击需要输入文字的位置，按住听写键说话，松开后自动输入。")
                    .font(.vbBody)
                    .foregroundColor(theme.textSecondary)
                    .padding(16)
            }
            ForEach(Array(recent.enumerated()), id: \.element.id) { index, record in
                VStack(spacing: 0) {
                    if index > 0 { RowDivider() }
                    RecordRow(text: record.text, time: Self.timeText(record.timestamp), lineLimit: 2)
                }
                .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
            }
        }
    }

    private static func timeText(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(.dateTime.hour().minute())
            : date.formatted(.dateTime.month().day().hour().minute())
    }
}
