import SwiftUI

/// Recognition model for 声音录制. Recordings transcribe with their
/// own local Qwen model, independent of voice input. Apple and 术语模式 are not
/// offered: neither copes with multilingual audio. The model loads when a
/// recording starts and unloads when it ends.
struct MeetingSettingsSection: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var meetingService: MeetingService

    var body: some View {
        SettingsGroup(title: "识别模型") {
            ForEach(Array([ASRModel.large, .small].enumerated()), id: \.element.id) { index, model in
                if index > 0 { RowDivider() }
                ModelOptionRow(model: model, isSelected: configManager.meetingASRModel == model) {
                    configManager.meetingASRModel = model
                }
            }
        }
        .disabled(isLocked)
        .opacity(isLocked ? 0.5 : 1)
    }

    private var isLocked: Bool { meetingService.state.isBusy || meetingService.modelDownload != nil }
}
