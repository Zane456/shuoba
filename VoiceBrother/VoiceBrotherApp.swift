import AVFoundation
import SwiftUI

@main
struct VoiceBrotherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    let configManager: ConfigManager
    let permissionManager: PermissionManager
    let voiceService: VoiceService
    let meetingService: MeetingService
    let themeManager: ThemeManager

    init() {
        // Install crash capture as the very first thing, before any model load,
        // so a startup crash still leaves a breadcrumb. Re-raises with the
        // default handler, so the OS crash report is unaffected.
        DebugLog.installCrashHandlers()

        // Bound MLX's GPU buffer cache before any model loads. Without this,
        // variable-length transcription intermediates accumulate in MLX's
        // recycle pool and process RSS grows to tens of GB after long use.
        // Must run BEFORE the --retranscribe early-exit below — that offline
        // path also loads a Qwen model and would otherwise run with MLX's
        // default (effectively unbounded) cache limit.
        MLXMemoryGovernor.configure()

        // Hidden launch path: re-transcribe an existing meeting WAV in a
        // chosen language and write a fresh markdown alongside. Used to
        // recover meetings that were captured under the wrong language hint.
        // Usage:
        //   VoiceBrother --retranscribe <wav> <language> <output_md> [model_id]
        // NOTE: no logLaunch() here — this headless path exits via exit() and
        // would otherwise leave a stale dirty-flag that mis-flags the next GUI
        // launch as an abnormal exit.
        if let opts = MeetingRetranscribeLauncher.parseArgs(CommandLine.arguments) {
            MeetingRetranscribeLauncher.runAndExit(options: opts)
        }

        // GUI launch breadcrumb + dirty-flag (flags abnormal prior exits).
        DebugLog.logLaunch()

        let config = ConfigManager()
        let permissions = PermissionManager()
        let voice = VoiceService(configManager: config)
        let meeting = MeetingService(configManager: config, voiceService: voice)
        let theme = ThemeManager()

        self.configManager = config
        self.permissionManager = permissions
        self.voiceService = voice
        self.meetingService = meeting
        self.themeManager = theme

        // Inject theme into overlay panel (separate NSPanel window hierarchy)
        RecordingOverlayPanel.shared.configure(themeManager: theme)

        // Wire the self-learning correction engine (loads rules learned in
        // previous sessions). Isolated subsystem — if it fails to load, voice
        // input keeps working with manual rules only.
        CorrectionLearningEngine.shared.configure(configManager: config)

        // Wire meeting toggle from keyboard shortcut to meeting service
        voice.meetingToggleAction = { [weak meeting] in
            meeting?.toggle()
        }

        // Menu bar status item — created on main thread after services exist.
        appDelegate.installMenuBar(voiceService: voice,
                                   meetingService: meeting,
                                   configManager: config)
    }

    /// Scene id of the single main window. Used by `openWindow(id:)` and the
    /// AppKit-side `WindowAccessor` bridge.
    static let mainWindowID = "main"

    var body: some Scene {
        // Single-instance `Window` (not `WindowGroup`): closing the main
        // window must be reversible. A WindowGroup window is *destroyed* on
        // close and dropped from `NSApp.windows`, so the menu-bar "显示主窗口"
        // had no window left to bring forward and silently no-op'd. A `Window`
        // scene lets `openWindow(id:)` recreate-or-focus the one instance.
        Window("说吧", id: Self.mainWindowID) {
            MainWindow()
                .environmentObject(configManager)
                .environmentObject(permissionManager)
                .environmentObject(voiceService)
                .environmentObject(meetingService)
                .environmentObject(themeManager)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 880, height: 760)
        .commands { MainCommands() }
    }
}

/// Bridges AppKit call-sites (menu bar, Dock reopen, ⌘,) to SwiftUI's
/// `openWindow` action so the single main `Window` can be recreated or
/// focused from outside the SwiftUI view tree. `open` is captured the first
/// time menus are built (see `MainCommands`) and stays valid
/// for the app's lifetime — including after the window has been closed.
@MainActor
final class MainWindowOpener: ObservableObject {
    static let shared = MainWindowOpener()
    private init() {}

    /// Set by `MainCommands`; calls `openWindow(id: "main")`.
    var open: (() -> Void)?

    /// Page the main window should turn to; it clears this once there.
    @Published var requestedPage: AppTab?

    /// Activate the app and recreate-or-focus the main window.
    func showMain(page: AppTab? = nil) {
        if let page { requestedPage = page }
        NSApp.activate(ignoringOtherApps: true)
        if let open {
            open()
        } else {
            // Fallback for the brief pre-capture moment at launch.
            for window in NSApp.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
            }
        }
    }
}

/// The app's menu commands. Also hands SwiftUI's `openWindow` to
/// `MainWindowOpener`: menus are built on every launch, whereas a login launch
/// creates no window to capture it from.
private struct MainCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        let _ = MainWindowOpener.shared.open = { openWindow(id: VoiceBrotherApp.mainWindowID) }
        CommandGroup(replacing: .appInfo) {
            Button("关于说吧") {
                NSApp.orderFrontStandardAboutPanel()
            }
        }
        // Standard ⌘, entry — recreate-or-focus the main window through the same
        // opener the menu bar uses, so it works even after the window was closed.
        CommandGroup(after: .appSettings) {
            Button("设置…") {
                MainWindowOpener.shared.showMain(page: .general)
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?

    /// Held for the whole process lifetime. Without it, AppKit's default
    /// sudden-termination + App Nap make this a candidate for the system to
    /// SIGKILL during idle resource reclamation — the app vanishes with no
    /// crash report and stays dead (must be reopened manually). That's fatal
    /// for a menu-bar push-to-talk tool that must answer the global hotkey at
    /// any moment. The assertion keeps it resident; any exit then runs through
    /// `applicationWillTerminate` (clean-exit breadcrumb) instead of a silent kill.
    private var residentActivityToken: NSObjectProtocol?
    private var dockIcon: DockIconController?
    private weak var voiceService: VoiceService?
    private weak var meetingService: MeetingService?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Opt out of the idle reclamation path described above.
        ProcessInfo.processInfo.disableSuddenTermination()
        residentActivityToken = ProcessInfo.processInfo.beginActivity(
            options: [.background, .suddenTerminationDisabled, .automaticTerminationDisabled],
            reason: "常驻菜单栏，需随时响应全局按键说话与 CGEventTap")

        dockIcon = DockIconController()

        // Here rather than in the main window's onAppear: macOS opens a login item
        // without creating the window, and the record key would stay dead.
        // Permissions granted later are picked up by the window's onChange.
        MainActor.assumeIsolated {
            voiceService?.startKeyboardListener()
            if AXIsProcessTrusted(), AVCaptureDevice.authorizationStatus(for: .audio) == .authorized {
                voiceService?.autoStart()
            }
        }
    }

    /// A login item, or `--hidden` from the nightly hotword job, should not put a
    /// window on screen. A login launch gets no window from the system; for
    /// `--hidden` SwiftUI still makes one, which is closed right away.
    private static var launchedHidden: Bool = {
        if CommandLine.arguments.contains("--hidden") { return true }
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }()

    static func closeMainWindowIfLaunchedHidden() {
        guard launchedHidden else { return }
        launchedHidden = false
        for window in NSApp.windows where window.canBecomeMain { window.alphaValue = 0 }
        DispatchQueue.main.async {
            for window in NSApp.windows where window.canBecomeMain {
                window.close()
                window.alphaValue = 1
            }
        }
    }

    /// ⌘Q while recording would cut the recording off without a word.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let meetingService,
              meetingService.state.isBusy || meetingService.isSummarizing else { return .terminateNow }
        let recording = meetingService.state.isBusy
        let alert = NSAlert()
        alert.messageText = recording ? "正在录音，退出将中断" : "正在生成摘要，退出将中断"
        alert.informativeText = recording ? "已录下的内容会保留，但不会生成摘要。" : "录音文字会保留，摘要不会生成。"
        alert.icon = NSApp.applicationIconImage
        alert.addButton(withTitle: recording ? "继续录音" : "继续生成")
        alert.addButton(withTitle: "退出")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Clean-exit breadcrumb clears the dirty-flag. Fires on ⌘Q / normal
        // quit but NOT on SIGKILL (force-quit, OOM) — so a surviving marker at
        // next launch pinpoints exactly the abnormal terminations.
        DebugLog.logCleanExit()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            // Same recreate-or-focus path as the menu bar; `sender.windows` is
            // empty once the single Window is closed, so the old loop no-op'd.
            MainActor.assumeIsolated { MainWindowOpener.shared.showMain() }
        }
        return true
    }

    @MainActor
    func installMenuBar(voiceService: VoiceService,
                        meetingService: MeetingService,
                        configManager: ConfigManager) {
        guard menuBarController == nil else { return }
        self.voiceService = voiceService
        self.meetingService = meetingService
        menuBarController = MenuBarController(
            voiceService: voiceService,
            meetingService: meetingService,
            configManager: configManager
        )
    }
}
