import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var permissionManager: PermissionManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var voiceService: VoiceService

    @Binding var isPresented: Bool
    @State private var currentStep = 0
    @State private var refreshTimer: Timer?
    @State private var isRelaunching = false
    /// User's test transcription. Driven by the regular voice-input pipeline
    /// — the TextEditor below is just a frontmost editable target, so when
    /// the user presses & holds the trigger key, TextInjector pastes here.
    @State private var testText: String = ""

    private let totalSteps = 5

    @State private var contentHeight: CGFloat = 600

    /// True once all three system permissions are granted. Drives the "show
    /// step 4 + 5" transition (we don't immediately close the sheet anymore —
    /// onboarding now also walks the user through trigger key + a test).
    private var allPermissionsGranted: Bool {
        permissionManager.status.allGranted
    }

    var body: some View {
        VStack(spacing: 0) {
            // Scrolls on small screens so the footer button stays reachable.
            ScrollView {
                scrollableContent
                    .background(GeometryReader { geo in
                        Color.clear
                            .onAppear { contentHeight = geo.size.height }
                            .onChange(of: geo.size.height) { _, height in contentHeight = height }
                    })
            }
            .frame(height: min(contentHeight, maxContentHeight))

            // Footer
            HStack(spacing: 6) {
                ForEach(0..<totalSteps, id: \.self) { step in
                    Circle()
                        .fill(stepIndicatorColor(step))
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.bottom, 12)

            Button {
                if permissionManager.needsRelaunch {
                    permissionManager.relaunchApp()
                } else {
                    configManager.onboardingDone = true
                    isPresented = false
                }
            } label: {
                let isPrimary = allPermissionsGranted || permissionManager.needsRelaunch
                Text(primaryButtonLabel)
                    .font(.system(size: 14, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isPrimary ? theme.accentFill : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(isPrimary ? Color.clear : theme.accent.opacity(0.6), lineWidth: 1)
                    )
                    .foregroundColor(isPrimary ? .white : theme.accent)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        // Width fixed; height intrinsic so the sheet grows to fit content
        // (steps 4 + 5 only appear once permissions are done, so the initial
        // sheet stays compact).
        .frame(width: 520)
        .background(theme.windowBackground)
        .foregroundColor(theme.textPrimary)
        .environment(\.colorScheme, theme.isDark ? .dark : .light)
        .onAppear {
            permissionManager.recheckAll()
            startRefreshTimer()
            updateCurrentStep()
        }
        .onDisappear {
            refreshTimer?.invalidate()
            refreshTimer = nil
        }
        .onChange(of: permissionManager.status) { _, _ in
            updateCurrentStep()
            if permissionManager.needsRelaunch {
                // Screen Recording just flipped denied → granted. Process must
                // relaunch before it can open capture streams; auto-trigger
                // rather than waiting for a click.
                guard !isRelaunching else { return }
                isRelaunching = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    permissionManager.relaunchApp()
                }
            }
            // No auto-close anymore — the user finishes by clicking
            // "开始使用" after seeing trigger key + test cards.
        }
    }

    private var maxContentHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 800) - 140
    }

    private var scrollableContent: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 10) {
                AppIconImage(size: 68)
                    .padding(.top, 32)

                Text("欢迎使用说吧")
                    .font(.vbSong(24))

                Text(allPermissionsGranted ? "设置听写按键并测试" : "语音在本机识别，不会上传。请授予以下权限")
                    .font(.system(size: 13))
                    .foregroundColor(theme.textSecondary)
            }

            // Steps — permission cards (steps 0-2) collapse to compact "✓"
            // rows once granted, freeing vertical space for steps 3-4.
            VStack(spacing: 8) {
                permissionCard(0, pane: .accessibility, title: "辅助功能",
                               desc: "用于监听按键和输入文字",
                               granted: permissionManager.status.accessibility,
                               action: { permissionManager.openAccessibilitySettings() })

                permissionCard(1, pane: .microphone, title: "麦克风",
                               desc: "用于录制语音",
                               granted: permissionManager.status.microphone,
                               action: { permissionManager.openMicrophoneSettings() })

                permissionCard(2, pane: .screenRecording, title: "屏幕录制",
                               desc: "用于录制系统声音",
                               granted: permissionManager.status.screenRecording,
                               action: { permissionManager.openScreenRecordingSettings() })

                if allPermissionsGranted && !permissionManager.needsRelaunch {
                    triggerKeyCard()
                    testRecordingCard()
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 24)
        }
        .padding(.bottom, 28)
    }

    // MARK: - Permission card

    /// Permission step with an inline System Settings illustration shown only
    /// while the step is current and the permission is still denied — once
    /// granted the card collapses to a compact "✓" row.
    private func permissionCard(_ step: Int,
                                pane: SystemSettingsIllustration.Pane,
                                title: String,
                                desc: String,
                                granted: Bool,
                                action: @escaping () -> Void) -> some View {
        let isCurrent = currentStep == step

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(granted ? theme.accent.opacity(0.12) : theme.surfaceBackground)
                        .frame(width: 40, height: 40)
                    Image(systemName: granted ? "checkmark" : pane.sidebarIcon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(granted ? theme.accent : (isCurrent ? theme.accent : theme.textTertiary))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(granted || isCurrent ? theme.textPrimary : theme.textTertiary)
                    if isCurrent && !granted {
                        Text(desc)
                            .font(.system(size: 12))
                            .foregroundColor(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer()

                if !granted && isCurrent {
                    Button {
                        action()
                    } label: {
                        Text("打开系统设置")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.accentFill))
                    }
                    .buttonStyle(PressStyle())
                }
            }

            if isCurrent && !granted {
                SystemSettingsIllustration(pane: pane)
                    .padding(.leading, 54)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.cardOverlayColor))
        .opacity(granted ? 0.7 : (isCurrent ? 1.0 : 0.5))
    }

    // MARK: - Step 4: Trigger key

    private func triggerKeyCard() -> some View {
        let isCurrent = currentStep == 3
        return HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(theme.accent.opacity(0.12))
                    .frame(width: 40, height: 40)
                Image(systemName: "keyboard")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(isCurrent ? theme.accent : theme.textTertiary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("听写按键")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
                Text("可在「听写」页更改")
                    .font(.system(size: 12))
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Picker("", selection: $configManager.triggerKey) {
                ForEach(TriggerKey.allCases) { key in
                    Text(key.displayName).tag(key.rawValue)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .onChange(of: configManager.triggerKey) { _, _ in voiceService.startKeyboardListener() }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.cardOverlayColor))
        .opacity(isCurrent ? 1.0 : 0.7)
    }

    // MARK: - Step 5: Test recording

    /// Test card — the TextEditor is just a frontmost editable target, so
    /// when the user presses & holds their trigger key, TextInjector pastes
    /// the transcription right here. No special "preview mode" needed.
    private func testRecordingCard() -> some View {
        let isCurrent = currentStep == 4
        let triggerName = TriggerKey(rawValue: configManager.triggerKey)?.displayName ?? "听写键"
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(theme.accent.opacity(0.12))
                        .frame(width: 40, height: 40)
                    Image(systemName: testText.isEmpty ? "mic.fill" : "checkmark")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(theme.accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(testText.isEmpty ? "测试" : "设置完成")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                    dictationStatus(triggerName)
                }
                Spacer()
            }

            TextEditor(text: $testText)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .frame(minHeight: 60, maxHeight: 90)
                .padding(8)
                .background(theme.surfaceBackground)
                .cornerRadius(8)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.border, lineWidth: 1))
                .padding(.leading, 54)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.cardOverlayColor))
        .opacity(isCurrent ? 1.0 : 0.7)
    }

    /// How to try it once dictation is ready; until then, why the key does nothing.
    @ViewBuilder private func dictationStatus(_ triggerName: String) -> some View {
        switch voiceService.state {
        case .ready, .recording, .transcribing:
            (Text("按住 ")
                + Text(triggerName).font(.system(size: 12, weight: .bold)).foregroundColor(theme.textPrimary)
                + Text(" 说话，松开后文字显示在下方"))
                .font(.system(size: 12))
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        case .downloading, .loading:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(loadingText)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundColor(theme.textSecondary)
            }
        case .error(let message):
            ProblemNote(text: message)
            LinkButton("重试") { voiceService.start() }
        case .stopped:
            Text(voiceService.state.displayText)
                .font(.system(size: 12))
                .foregroundColor(theme.textSecondary)
            LinkButton("开启听写") { voiceService.start() }
        }
    }

    private var loadingText: String {
        guard voiceService.state == .downloading, let progress = voiceService.downloadProgress else {
            return voiceService.state.displayText
        }
        return "\(voiceService.state.displayText) \(progress.percentageText)"
    }

    // MARK: - Footer helpers

    private var primaryButtonLabel: String {
        if permissionManager.needsRelaunch { return "重启以生效" }
        if allPermissionsGranted { return "开始使用" }
        return "稍后设置"
    }

    private func stepIndicatorColor(_ step: Int) -> Color {
        if step < currentStep || (allPermissionsGranted && step <= 2) {
            return theme.accent
        }
        return step == currentStep ? theme.accent : theme.border
    }

    private func updateCurrentStep() {
        let s = permissionManager.status
        if !s.accessibility { currentStep = 0 }
        else if !s.microphone { currentStep = 1 }
        else if !s.screenRecording { currentStep = 2 }
        else if !testText.isEmpty { currentStep = 4 }
        else { currentStep = 3 }
    }

    private func startRefreshTimer() {
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
            permissionManager.recheckAll()
        }
    }
}
