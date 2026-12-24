import CoreGraphics
import SwiftUI

/// Long recording + transcript + AI summary. The start/stop control is the main
/// action and stays on top; settings follow.
struct MeetingTab: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var meetingService: MeetingService
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        SettingsPage(title: "录音") {
            VStack(spacing: 12) {
                recordingControlCard
                if meetingService.isSummarizing { summarizingCard }
                if let err = meetingService.summaryError { summaryErrorCard(err) }
            }
            recordingOptions
            MoreSettings(page: "meeting") { MeetingSettingsSection() }
        }
    }

    private var isRecording: Bool { meetingService.state == .recording }

    // MARK: - Main Recording Control

    private var recordingControlCard: some View {
        let isPreparing = meetingService.state == .preparing
        let isWorking = meetingService.state.isBusy && !isRecording && !isPreparing
        let isDownloading = meetingService.modelDownload != nil
        let needsModel = !meetingService.state.isBusy && !ModelStore.isInstalled(configManager.meetingASRModel)

        return HStack(spacing: 18) {
            Image(systemName: isRecording ? "stop.fill" : "record.circle")
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(isRecording ? theme.statusFail : theme.accent)
                .frame(width: 56, height: 56)
                .background(Circle().fill((isRecording ? theme.statusFail : theme.accent).opacity(0.14)))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(headline).font(.vbSong(19, bold: true)).foregroundColor(theme.textPrimary)
                if isRecording {
                    Text(formatDuration(meetingService.elapsedSeconds))
                        .font(.vbNumber(26).monospacedDigit())
                        .foregroundColor(theme.textPrimary)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.2), value: meetingService.elapsedSeconds)
                } else if case .error(let message) = meetingService.state {
                    Text(message)
                        .font(.vbCaption)
                        .foregroundColor(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 6) {
                        Text("同时长按左右")
                        Chip(text: "⌘")
                        Text("可开始或结束")
                    }
                    .font(.vbCaption)
                    .foregroundColor(theme.textSecondary)
                }
            }
            Spacer(minLength: 12)

            Button(isDownloading ? "取消下载" : needsModel ? "下载模型"
                   : isPreparing ? "取消" : isRecording ? "停止录音" : "开始录音") {
                if isDownloading { meetingService.cancelModelDownload() }
                else if needsModel { meetingService.downloadModel() }
                else { meetingService.toggle() }
            }
                .buttonStyle(CodexPrimaryButtonStyle(minHeight: 36))
                .disabled(isWorking)
                .opacity(isWorking ? 0.5 : 1)
        }
        .padding(20)
        .glassCard()
    }

    private var headline: String {
        if let p = meetingService.modelDownload { return "正在下载识别模型 \(Int(p * 100))%" }
        switch meetingService.state {
        case .recording: return "正在录音"
        case .preparing:
            if let p = meetingService.prepareProgress, p < 1 {
                return "正在加载识别模型 \(Int(p * 100))%"
            }
            return "正在加载识别模型"
        case .finishing: return "正在保存"
        case .summarizing: return "正在生成摘要"
        case .error where !ModelStore.isInstalled(configManager.meetingASRModel): return "缺少识别模型"
        case .error: return "录音出错"
        case .idle: return "录音并转为文字"
        }
    }

    // MARK: - Options

    private var recordingOptions: some View {
        // Both options are read once when a recording starts.
        let locked = meetingService.state.isBusy
        // On without permission, only the microphone gets recorded — say so.
        let missingPermission = configManager.meetingScreenRecording && !CGPreflightScreenCaptureAccess()

        return SettingsGroup(title: "选项") {
            VStack(alignment: .leading, spacing: 0) {
                ToggleRow(title: "同时录屏",
                          isOn: $configManager.meetingScreenRecording)
                if missingPermission {
                    ProblemNote(text: "缺少屏幕录制权限，仅录下麦克风声音")
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }
                if configManager.meetingScreenRecording {
                    RowDivider()
                    SettingsRow(title: "画面清晰度") {
                        Picker("画面清晰度", selection: Binding(
                            get: { configManager.meetingVideoQuality },
                            set: { configManager.meetingVideoQuality = $0 }
                        )) {
                            ForEach(MeetingVideoQuality.allCases) { Text($0.displayName).tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                }
            }
            .disabled(locked)
            .opacity(locked ? 0.5 : 1)

            RowDivider()
            LLMSwitchRows(title: "自动生成摘要",
                          subtitle: "文字将发送至云端",
                          isOn: Binding(get: { configManager.meetingLLMEnabled },
                                        set: { configManager.meetingLLMEnabled = $0 }))
            RowDivider()
            SettingsRow(title: "录音文件夹", subtitle: configManager.meetingSavePath.abbreviatingHome) {
                LinkButton("更改", action: chooseSavePath)
                    .disabled(locked)
                LinkButton("打开") {
                    let url = URL(fileURLWithPath: configManager.meetingSavePath)
                    // Created on first recording otherwise; opening a missing folder does nothing.
                    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    private func chooseSavePath() {
        let panel = NSOpenPanel()
        panel.title = "选择录音文件夹"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let url = panel.urls.first {
            configManager.meetingSavePath = url.path
            meetingService.savePath = url.path
        }
    }

    // MARK: - Summary

    private var summarizingCard: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("正在生成摘要").font(.vbBody).foregroundColor(theme.textSecondary)
            Spacer()
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - Summary error

    private func summaryErrorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13))
                .foregroundColor(theme.statusFail)
            VStack(alignment: .leading, spacing: 3) {
                Text("摘要生成失败").font(.vbBodyStrong).foregroundColor(theme.textPrimary)
                Text(message)
                    .font(.vbCaption)
                    .foregroundColor(theme.textSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if let path = meetingService.failedSummaryPath {
                LinkButton("重试") { meetingService.summarize(path: path) }
            }
            LinkButton("关闭") { meetingService.summaryError = nil }
        }
        .padding(16)
        .glassCard()
    }

    private func formatDuration(_ totalSeconds: Int) -> String {
        String(format: "%02d:%02d:%02d", totalSeconds / 3600, totalSeconds % 3600 / 60, totalSeconds % 60)
    }
}
