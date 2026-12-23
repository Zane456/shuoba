import SwiftUI

/// On/off row for a cloud-LLM feature plus its connection state. Voice polish
/// and recording summary share one provider / key and therefore one warm-up
/// state, so they share this view too.
struct LLMSwitchRows: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var voiceService: VoiceService
    @EnvironmentObject private var theme: ThemeManager

    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        ToggleRow(title: title, subtitle: subtitle, isOn: $isOn)
        if isOn {
            status
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                // A failure from hours ago (quota, network) may be over by now.
                .onAppear { if case .failed = voiceService.llmWarmupState { voiceService.warmUpLLM() } }
        }
    }

    @ViewBuilder private var status: some View {
        if isUnconfigured {
            ProblemNote(text: "未填写 API Key，请在「设置 → 更多设置」中填写")
        } else {
            switch voiceService.llmWarmupState {
            case .idle: StatusLine(color: theme.textTertiary, text: "已开启")
            case .connecting: StatusLine(color: theme.textTertiary, text: "正在连接")
            case .ready: StatusLine(color: theme.statusOK, text: "已就绪")
            case .failed(let message):
                VStack(alignment: .leading, spacing: 4) {
                    StatusLine(color: theme.statusFail, text: "连接失败") { voiceService.warmUpLLM() }
                    if !message.isEmpty {
                        Text(Self.plainReason(message))
                            .font(.vbSmall)
                            .foregroundColor(theme.textTertiary)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 15)
                            .help(message)
                    }
                }
            }
        }
    }

    /// The usual causes in plain words; the original stays in the tooltip.
    private static func plainReason(_ message: String) -> String {
        if message.contains("429") || message.contains("1310") {
            let reset = message.range(of: #"\d{4}-(\d{2}-\d{2} \d{2}:\d{2})"#, options: .regularExpression)
                .map { "，\(message[$0].dropFirst(5)) 恢复" } ?? ""
            return "云端额度已用尽" + reset
        }
        if message.contains("401") || message.contains("403") { return "API Key 无效，请在「设置 → 更多设置」中检查" }
        return message
    }

    /// On, but with no usable key every call silently falls back.
    private var isUnconfigured: Bool {
        guard let provider = LLMProvider(rawValue: configManager.llmProvider),
              provider != .none else { return true }
        guard provider.requiresAPIKey else { return false }
        let key = configManager.llmCredentials[provider.rawValue]?.apiKey ?? ""
        return key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
