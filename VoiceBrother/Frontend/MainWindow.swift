import SwiftUI

/// Sidebar pages, in display order. 首页 is the launch page.
enum AppTab: String, CaseIterable {
    case home = "首页"
    case voice = "听写"
    case meeting = "录音"
    case history = "历史"
    case general = "设置"

    var icon: String {
        switch self {
        case .home: return "house"
        case .voice: return "waveform"
        case .meeting: return "record.circle"
        case .history: return "clock"
        case .general: return "slider.horizontal.3"
        }
    }
}

struct MainWindow: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var permissionManager: PermissionManager
    @EnvironmentObject private var voiceService: VoiceService
    @EnvironmentObject private var meetingService: MeetingService
    @EnvironmentObject private var theme: ThemeManager

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedTab: AppTab = .home
    @State private var showOnboarding = false
    @State private var sentences = 0
    @Namespace private var sidebarSelection

    /// True while the main window chrome (not a text field) holds keyboard
    /// focus — gates arrow-key tab navigation so it never fights text editing.
    @FocusState private var windowFocused: Bool

    private static let sidebarWidth: CGFloat = 184

    var body: some View {
        GeometryReader { geometry in
            let skyHeight = SkyView.height(inWindow: geometry.size.height)
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    SkyView(isRecording: isListening, sentences: sentences, height: skyHeight,
                            lift: selectedTab == .home ? 0 : 1,
                            stripMaxX: Self.columnRight(inWindow: geometry.size.width) - 174)
                    theme.sky.nearRidge  // the sidebar's ground, down to the bottom
                }
                pageSheet(skyHeight: skyHeight)

                VStack(spacing: 0) {
                    Group {
                        switch selectedTab {
                        case .general:
                            GeneralTab()
                        case .voice:
                            VoiceTab()
                        case .meeting:
                            MeetingTab()
                        case .history:
                            HistoryTab()
                        case .home:
                            HomeTab(skyHeight: skyHeight, onNavigate: select)
                        }
                    }
                    // `.id` gives each tab its own identity so SwiftUI runs a
                    // transition on switch. The old page is gone before the new
                    // one shows, or their texts overlap.
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 10))
                            .animation(.easeOut(duration: 0.24).delay(0.1)),
                        removal: .opacity.animation(.easeOut(duration: 0.09))
                    ))
                    .id(selectedTab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.leading, Self.sidebarWidth)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                sidebar
                    .frame(width: Self.sidebarWidth, height: geometry.size.height)
            }
            // The page rises over the sky (or sinks back) while the selection slides along.
            // Here, not withAnimation: that also animates the window's own size, and
            // resizing at that moment sends AppKit into a layout loop that crashes.
            .animation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.12), value: selectedTab)
            .overlay(alignment: .bottomTrailing) {
                VStack(spacing: 8) {
                    // Screen Recording just got granted — macOS needs a relaunch
                    // before the process can actually start capturing, so show an
                    // explicit banner with a one-click restart.
                    if permissionManager.needsRelaunch {
                        relaunchBanner
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    // Persistent banner on every tab while dictation can't work. Screen
                    // Recording only matters for recordings, so only 录音 asks for it.
                    if needsPermissionBanner {
                        permissionBanner
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(width: max(geometry.size.width - Self.sidebarWidth - 40, 0))
                .padding(20)
            }
            .animation(.easeInOut(duration: 0.25), value: needsPermissionBanner)
        }
        .background(theme.windowBackground.ignoresSafeArea())
        .ignoresSafeArea()
        // Round the window's outer corners more aggressively than the macOS
        // default — matches System Settings' visual softness. macOS Sequoia
        // ships ~10pt; bumping to 16pt + continuous curve reads as the
        // "rounded panel" the design references call out.
        .modifier(WindowCornerRadius(radius: 16))
        // Force every native control (segmented picker, menus, fields) onto the
        // app's blue — without this they inherit the macOS system accent, which
        // renders purple/pink/etc. on users who changed it.
        .tint(theme.accent)
        // Native controls otherwise follow the system even where the app does not.
        .environment(\.colorScheme, theme.isDark ? .dark : .light)
        .frame(minWidth: 720, minHeight: 600)
        // Arrow-key sidebar navigation. The window chrome is focusable (ring
        // hidden) so up/down can walk the tabs; the guard makes sure a focused
        // text field keeps its own arrow-key cursor movement.
        .focusable()
        .focusEffectDisabled()
        .focused($windowFocused)
        .onMoveCommand { direction in
            guard windowFocused else { return }
            switch direction {
            case .up: cycleTab(by: -1)
            case .down: cycleTab(by: 1)
            default: break
            }
        }
        .onAppear {
            // Only open onboarding when the user hasn't finished it yet.
            // After the user dismisses once (skip or complete), we switch to
            // the in-window permission banner instead of re-popping the sheet
            // on every status change.
            if !configManager.onboardingDone { showOnboarding = true }
            windowFocused = true
            AppDelegate.closeMainWindowIfLaunchedHidden()
        }
        .onChange(of: permissionManager.status) { oldStatus, newStatus in
            // The key listener can only be built with the permission in place.
            if newStatus.accessibility, !oldStatus.accessibility {
                voiceService.startKeyboardListener()
            }
            // Only when it just became possible: dictation the user turned off stays off.
            if newStatus.voiceReady, !oldStatus.voiceReady { voiceService.autoStart() }
            // Do NOT re-open onboarding here — once the user has dismissed it,
            // the permission banner is the path back to the system settings.
        }
        .onReceive(MainWindowOpener.shared.$requestedPage) { page in
            guard let page else { return }
            select(page)
            DispatchQueue.main.async { MainWindowOpener.shared.requestedPage = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: .historyStoreDidChange)) { _ in
            if voiceService.state == .ready || voiceService.state == .transcribing { sentences += 1 }
        }
        .onChange(of: showOnboarding) { _, isShowing in
            if !isShowing {
                windowFocused = true
                voiceService.autoStart()
            }
        }
        .sheet(isPresented: $showOnboarding) {
            // A sheet is hosted in its own window — re-apply the app tint so its
            // controls don't fall back to the macOS system accent (purple/pink).
            OnboardingView(isPresented: $showOnboarding)
                .tint(theme.accent)
        }
    }

    // MARK: - Permission Banner

    private var needsPermissionBanner: Bool {
        let status = permissionManager.status
        return !status.voiceReady || (selectedTab == .meeting && !status.screenRecording)
    }

    private var permissionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(theme.warning)
            Text(missingPermissionsText)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(theme.textPrimary)
            Spacer()
            Button("去授权") { showOnboarding = true }
                .buttonStyle(CodexPrimaryButtonStyle(minHeight: 26))
                .accessibilityLabel("打开权限设置")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.warningBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(theme.warningBorder, lineWidth: 1)
        )
    }

    private var relaunchBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.clockwise.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(theme.accent)
            Text("屏幕录制权限已授予，需要重启说吧才能生效")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(theme.textPrimary)
            Spacer()
            Button("立即重启") { permissionManager.relaunchApp() }
                .buttonStyle(CodexPrimaryButtonStyle(minHeight: 26))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.accent.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(theme.accent.opacity(0.35), lineWidth: 1)
        )
    }

    private var missingPermissionsText: String {
        var missing: [String] = []
        if !permissionManager.status.accessibility { missing.append("辅助功能") }
        if !permissionManager.status.microphone { missing.append("麦克风") }
        if !permissionManager.status.screenRecording { missing.append("屏幕录制") }
        let impact = permissionManager.status.voiceReady ? "录音无法包含系统声音" : "听写不可用"
        return "缺少权限：\(missing.joined(separator: " · ")) — \(impact)"
    }

    /// Right edge of the content column.
    private static func columnRight(inWindow width: CGFloat) -> CGFloat {
        let page = width - sidebarWidth
        return sidebarWidth + min(page - PageMetrics.horizontal, (page + PageMetrics.columnWidth) / 2)
    }

    // MARK: - Sidebar

    /// The page surface. On 首页 it stays below the horizon; elsewhere it slides up and
    /// leaves a strip of sky for the title. The sidebar always sits on the sky.
    private func pageSheet(skyHeight: CGFloat) -> some View {
        let isHome = selectedTab == .home
        return UnevenRoundedRectangle(topLeadingRadius: isHome ? 0 : 18, style: .continuous)
            .fill(theme.windowBackground)
            .overlay(alignment: .top) {
                // In dark mode the hill fades into the page; a straight edge between two
                // dark blues looks like a mistake.
                LinearGradient(colors: [theme.sky.nearRidge, theme.windowBackground], startPoint: .top, endPoint: .bottom)
                    .frame(height: 56)
                    .opacity(isHome && theme.isDark ? 1 : 0)
            }
            .padding(.leading, isHome ? 0 : Self.sidebarWidth)
            .padding(.top, isHome ? skyHeight : PageMetrics.header)
    }

    private var isListening: Bool {
        voiceService.state == .recording || meetingService.state == .recording
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                // Line mark in the sky's own ink: no tile, so it belongs to the picture.
                Image("AppLogoMark")
                    .renderingMode(.template)
                    .resizable()
                    .frame(width: 28, height: 28)
                    .frame(width: 20) // the icon column below
                    .accessibilityHidden(true)
                Text("说吧")
                    .font(.vbSong(20, bold: true))
                    .lineLimit(1)
            }
            .foregroundColor(theme.sky.ink)
            .padding(.horizontal, 10)
            .padding(.bottom, 16)
            ForEach(AppTab.allCases, id: \.self) { navItem(for: $0) }
            Spacer()
            // Only when it is not simply ready: 首页 already says that.
            if let serviceStatus { HStack(spacing: 8) {
                Circle().fill(serviceStatus.color).frame(width: 7, height: 7)
                Text(serviceStatus.text)
                    .font(.vbCaption)
                    .foregroundColor(selectedTab == .home ? theme.textSecondary : theme.sky.ridgeInk)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 46) // clear the traffic lights
        .padding(.horizontal, 12)
        .padding(.bottom, 18)
    }

    private var serviceStatus: (text: String, color: Color)? {
        if meetingService.state == .recording { return ("正在录音", theme.statusFail) }
        switch voiceService.state {
        case .ready, .recording, .transcribing: return nil
        case .loading, .downloading, .stopped: return (voiceService.state.displayText, theme.textTertiary)
        case .error: return (voiceService.startsWithoutDownload ? "听写出错" : "缺少识别模型", theme.statusFail)
        }
    }

    private func navItem(for tab: AppTab) -> some View {
        let isSelected = selectedTab == tab

        return Button { select(tab) } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.icon)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 20)
                Text(tab.rawValue)
                    .font(.vbSong(15, bold: true))
                Spacer(minLength: 0)
            }
            .foregroundColor(theme.sky.ink.opacity(isSelected ? 1 : 0.86))
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
                ZStack {
                    if isSelected {
                        RoundedRectangle(cornerRadius: theme.radiusMd, style: .continuous)
                            .fill(theme.skyHighlight)
                            .matchedGeometryEffect(id: "selection", in: sidebarSelection)
                    }
                }
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .focusable(false)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func select(_ tab: AppTab) {
        selectedTab = tab // animated in `body`
    }

    /// Up/down arrow keys walk the sidebar. Clamped at both ends (no wrap).
    private func cycleTab(by delta: Int) {
        let tabs = AppTab.allCases
        guard let idx = tabs.firstIndex(of: selectedTab) else { return }
        let next = min(max(idx + delta, 0), tabs.count - 1)
        guard next != idx else { return }
        select(tabs[next])
    }
}
