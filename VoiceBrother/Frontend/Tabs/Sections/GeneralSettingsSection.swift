import SwiftUI

/// 设置 page. The few switches most people want come first; the rest sits behind
/// 更多设置.
struct GeneralSettingsSection: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var voiceService: VoiceService

    var body: some View {
        SettingsGroup {
            LaunchRow()
            RowDivider()
            ToggleRow(title: "过滤语气词", subtitle: "如「嗯」「啊」「那个」",
                      isOn: $configManager.removeFillers)
            RowDivider()
            ToggleRow(title: "保留句尾标点", isOn: $configManager.trailingPunctuation)
            RowDivider()
            ToggleRow(title: "蓝牙耳机使用电脑麦克风", subtitle: "保持耳机音质，远离电脑时请关闭",
                      isOn: $configManager.builtInMicWithHeadset)
        }

        MoreSettings(page: "general") {
            // One API config for both the polish and the summary switch.
            LLMConfigCard()

            SettingsGroup(title: "输入方式") {
                ToggleRow(title: "逐字输入", isOn: $configManager.typewriterMode)
                RowDivider()
                ToggleRow(title: "保留剪贴板内容", isOn: $configManager.preserveClipboard)
                RowDivider()
                ToggleRow(title: "空格键切换输入位置", subtitle: "听写时按空格键，输入位置切换至鼠标处",
                          isOn: Binding(get: { voiceService.spaceReposition },
                                        set: { voiceService.spaceReposition = $0 }))
                RowDivider()
                ToggleRow(title: "统一专有名词写法", subtitle: "G L M → GLM",
                          isOn: $configManager.hotwordSnapping)
            }

            // Older records and recordings are deleted automatically.
            SettingsGroup(title: "自动删除") {
                retentionRow(title: "听写记录", selection: $configManager.historyRetentionMonths)
                RowDivider()
                retentionRow(title: "录音文件", selection: $configManager.meetingRetentionMonths)
            }
        }
    }

    /// Retention dropdown options, in months. 12 = 一年 (the cap).
    private static let retentionOptions = [1, 2, 3, 4, 5, 6, 12]

    private static func retentionLabel(_ months: Int) -> String {
        months >= 12 ? "一年后" : "\(months) 个月后"
    }

    private func retentionRow(title: String, selection: Binding<Int>) -> some View {
        SettingsRow(title: title) {
            Picker(title, selection: selection) {
                ForEach(Self.retentionOptions, id: \.self) { months in
                    Text(Self.retentionLabel(months)).tag(months)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
    }
}
