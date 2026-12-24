import AppKit
import Combine
import SwiftUI

/// Owns the menu bar icon and its menu. The menu is built once and updated in place,
/// so it stays correct while it is open.
@MainActor
final class MenuBarController: NSObject {

    private let voiceService: VoiceService
    private let meetingService: MeetingService
    private let configManager: ConfigManager

    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()

    private let hintItem = NSMenuItem()
    private let meetingItem = NSMenuItem()
    private let voiceItem = NSMenuItem()

    init(voiceService: VoiceService, meetingService: MeetingService, configManager: ConfigManager) {
        self.voiceService = voiceService
        self.meetingService = meetingService
        self.configManager = configManager
        super.init()
        statusItem = NSStatusBar.system.statusItem(withLength: Self.iconOnlyLength)
        statusItem.menu = makeMenu()
        observeState()
        refresh()
    }

    /// Matches the width of the system's own status items (Wi-Fi, battery);
    /// `variableLength` and `squareLength` both end up wider.
    private static let iconOnlyLength: CGFloat = 24

    private func observeState() {
        // `receive(on:)` delivers after the property has changed.
        Publishers.MergeMany(
            voiceService.$state.map { _ in () }.eraseToAnyPublisher(),
            meetingService.$state.map { _ in () }.eraseToAnyPublisher(),
            meetingService.$elapsedSeconds.map { _ in () }.eraseToAnyPublisher(),
            configManager.objectWillChange.map { _ in () }.eraseToAnyPublisher()
        )
        // A run-loop scheduler would hold these back until an open menu closes.
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.refresh() }
        .store(in: &cancellables)
    }

    // MARK: - Menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        // Otherwise AppKit re-enables every item that has an action, and a greyed-out
        // one still works.
        menu.autoenablesItems = false

        // Clickable, since a disabled item is drawn too faint to read.
        configure(hintItem, action: #selector(showHintPage))
        menu.addItem(hintItem)
        menu.addItem(.separator())

        configure(meetingItem, icon: "record.circle", action: #selector(toggleMeeting))
        menu.addItem(meetingItem)
        menu.addItem(.separator())

        menu.addItem(switchItem("AI 润色", icon: "wand.and.stars", \.cloudLLMEnabled, tracksConnection: true))
        menu.addItem(switchItem("AI 摘要", icon: "doc.text", \.meetingLLMEnabled, tracksConnection: false))
        menu.addItem(.separator())

        configure(voiceItem, icon: "waveform", action: #selector(toggleVoice))
        menu.addItem(voiceItem)
        let open = NSMenuItem(title: "打开说吧", action: nil, keyEquivalent: "")
        configure(open, icon: "macwindow", action: #selector(showMainWindow))
        menu.addItem(open)
        let settings = NSMenuItem(title: "设置…", action: nil, keyEquivalent: ",")
        configure(settings, icon: "slider.horizontal.3", action: #selector(showSettings))
        menu.addItem(settings)
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出说吧", action: nil, keyEquivalent: "q")
        configure(quit, icon: "power", action: #selector(quitApp))
        menu.addItem(quit)
        return menu
    }

    private func configure(_ item: NSMenuItem, icon: String? = nil, action: Selector) {
        item.target = self
        item.action = action
        if let icon { item.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) }
    }

    /// Same switch as in the main window. The menu stays open so the change is seen.
    private func switchItem(_ title: String, icon: String, _ keyPath: ReferenceWritableKeyPath<ConfigManager, Bool>,
                            tracksConnection: Bool) -> NSMenuItem {
        let item = NSMenuItem()
        item.view = MenuSwitchItemView(configManager: configManager, voiceService: voiceService, keyPath: keyPath,
                                       icon: icon, title: title, tracksConnection: tracksConnection)
        return item
    }

    // MARK: - State

    private func refresh() {
        refreshButton()

        hintItem.title = hintText

        switch meetingService.state {
        case .idle, .error: meetingItem.title = "开始录音"
        case .preparing: meetingItem.title = "取消录音"
        case .recording: meetingItem.title = "停止录音"
        case .finishing: meetingItem.title = "正在保存录音…"
        case .summarizing: meetingItem.title = "正在生成摘要…"
        }
        switch meetingService.state {
        case .finishing, .summarizing: meetingItem.isEnabled = false
        default: meetingItem.isEnabled = true
        }

        switch voiceService.state {
        case .stopped: voiceItem.title = "开启听写"
        case .error: voiceItem.title = "重新开启听写"
        case .downloading where !voiceService.startsWithoutDownload: voiceItem.title = "取消下载模型"
        default: voiceItem.title = "关闭听写"
        }
        switch voiceService.state {
        case .downloading, .loading: voiceItem.isEnabled = !voiceService.startsWithoutDownload
        default: voiceItem.isEnabled = true
        }
        if voiceService.state.isIdle, !voiceService.startsWithoutDownload { voiceItem.title = "下载识别模型…" }
    }

    /// What to do now, or what is going on.
    private var hintText: String {
        if meetingService.state != .idle { return meetingService.state.displayText }
        guard voiceService.state == .ready else { return voiceService.state.displayText }
        let key = TriggerKey(rawValue: configManager.triggerKey)?.displayName ?? "听写键"
        return "按住 \(key) 说话" + (configManager.asrProviderType == "cloud" ? "（云端识别）" : "")
    }

    private func refreshButton() {
        guard let button = statusItem.button else { return }
        let isRecording = meetingService.state == .recording
        button.image = isRecording ? StatusBarIcon.recording() : StatusBarIcon.idle()
        button.contentTintColor = isRecording ? .systemRed : nil
        // Dimmed when the record key would do nothing.
        button.appearsDisabled = voiceService.state.isIdle && !isRecording
        button.toolTip = hintText
        // Only a long recording shows its time: the user relies on it, while dictation
        // is over in seconds.
        button.attributedTitle = NSAttributedString(
            string: isRecording ? " " + formatElapsed(meetingService.elapsedSeconds) : "",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)])
        button.imagePosition = isRecording ? .imageLeading : .imageOnly
        statusItem.length = isRecording ? NSStatusItem.variableLength : Self.iconOnlyLength
    }

    private func formatElapsed(_ totalSeconds: Int) -> String {
        let h = totalSeconds / 3600, m = (totalSeconds % 3600) / 60, s = totalSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    // MARK: - Actions

    @objc private func toggleVoice() {
        switch voiceService.state {
        case .stopped, .error:
            // The window shows the size and has the button that downloads.
            if voiceService.startsWithoutDownload { voiceService.start() }
            else { MainWindowOpener.shared.showMain(page: .voice) }
        case .ready, .recording, .transcribing, .downloading: voiceService.stop()
        default: break
        }
    }

    @objc private func toggleMeeting() { meetingService.toggle() }
    @objc private func showMainWindow() { MainWindowOpener.shared.showMain() }
    /// The page where the key can be changed, or the one that shows what is wrong.
    @objc private func showHintPage() {
        if meetingService.state != .idle { return MainWindowOpener.shared.showMain(page: .meeting) }
        MainWindowOpener.shared.showMain(page: voiceService.state == .ready ? .voice : .home)
    }
    @objc private func showSettings() { MainWindowOpener.shared.showMain(page: .general) }
    @objc private func quitApp() { NSApp.terminate(nil) }
}

// MARK: - Switch row

private final class MenuRowHoverState: ObservableObject {
    @Published var isHovered = false
}

/// Icon, title, switch. System colours plus the app's blue, never `ThemeManager`: the
/// menu follows the system appearance, which can differ from the app's own.
private struct MenuSwitchRow: View {
    @ObservedObject var configManager: ConfigManager
    @ObservedObject var voiceService: VoiceService
    @ObservedObject var hover: MenuRowHoverState
    @Environment(\.colorScheme) private var colorScheme
    let icon: String
    let title: String
    let keyPath: ReferenceWritableKeyPath<ConfigManager, Bool>
    let tracksConnection: Bool

    private var isOn: Bool { configManager[keyPath: keyPath] }
    private var accent: Color {
        colorScheme == .dark ? Color(red: 0x5E / 255, green: 0xA2 / 255, blue: 1)
                             : Color(red: 0x2A / 255, green: 0x6F / 255, blue: 0xD0 / 255)
    }
    private var hasFailed: Bool {
        guard tracksConnection, isOn, case .failed = voiceService.llmWarmupState else { return false }
        return true
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .frame(width: 18)
            Text(title).font(.system(size: 13))
            if hasFailed { Text("连接失败").font(.system(size: 11)).foregroundStyle(.red) }
            Spacer(minLength: 8)
            Capsule()
                .fill(isOn ? accent : Color.primary.opacity(0.18))
                .frame(width: 30, height: 17)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(.white).frame(width: 13, height: 13).padding(2)
                }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.primary.opacity(hover.isHovered ? 0.09 : 0))
            .padding(.horizontal, 5))
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.18), value: isOn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "已开启" : "已关闭")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { configManager[keyPath: keyPath].toggle() }
    }
}

private final class MenuSwitchItemView: NSView {
    private let configManager: ConfigManager
    private let keyPath: ReferenceWritableKeyPath<ConfigManager, Bool>
    private let hoverState = MenuRowHoverState()

    init(configManager: ConfigManager, voiceService: VoiceService,
         keyPath: ReferenceWritableKeyPath<ConfigManager, Bool>, icon: String, title: String, tracksConnection: Bool) {
        self.configManager = configManager
        self.keyPath = keyPath
        super.init(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        autoresizingMask = .width // the menu may be wider

        let hosting = NSHostingView(rootView: MenuSwitchRow(
            configManager: configManager, voiceService: voiceService, hover: hoverState,
            icon: icon, title: title, keyPath: keyPath, tracksConnection: tracksConnection))
        hosting.frame = bounds
        hosting.autoresizingMask = [.width, .height]
        addSubview(hosting)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseEntered(with event: NSEvent) { hoverState.isHovered = true }
    override func mouseExited(with event: NSEvent) { hoverState.isHovered = false }
    override func mouseUp(with event: NSEvent) { configManager[keyPath: keyPath].toggle() }
}
