import SwiftUI

struct VoiceSettingsSection: View {
    @EnvironmentObject var configManager: ConfigManager
    @EnvironmentObject var voiceService: VoiceService
    @EnvironmentObject var permissionManager: PermissionManager
    @EnvironmentObject var theme: ThemeManager

    @State var previousModel: String = ""
    @State var previousTriggerKey: String = ""

    // Cloud switch confirmation (only ASR has local↔cloud toggle now)
    @State var showASRCloudConfirm = false

    /// Whether the Apple engine's model asset for the selected 识别语言 is on the
    /// machine. nil = unknown / not applicable (pre-macOS 26). Refreshed by a
    /// `.task(id:)` on the language picker, because a missing asset makes the
    /// first recording silently fall back to the legacy engine.
    @State var appleLanguageAssetReady: Bool? = nil

    // Prompt preset save dialog
    @State var showSavePolishPresetSheet = false
    @State var newPolishPresetName = ""

    // Vocabulary state
    @State var newHotword = ""
    @State var showHotwordField = false
    @State var hotwordsExpanded = false
    @State var hotwordsHeight: CGFloat = 0
    @State var rulesExpanded = false
    @State var lastTouchedRuleId: UUID? = nil
    @State var showNewRuleEditor = false
    @State var newRuleFrom = ""
    @State var newRuleTo = ""
    @State var editingRuleId: UUID? = nil
    @State var editFrom = ""
    @State var editTo = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            triggerKeyGroup
            hotwordsGroup
            replacementRulesGroup
            MoreSettings(page: "voice") {
                asrModelGroup
                polishGroup
            }
        }
        .alert("切换到云端语音识别？", isPresented: $showASRCloudConfirm) {
            Button("取消", role: .cancel) {}
            Button("我已了解，使用云端") {
                configManager.asrProviderType = "cloud"
                if !voiceService.state.isIdle { voiceService.stop() }
            }
        } message: {
            Text("音频将通过网络发送至所选云端服务商，受其隐私政策约束。请勿用于敏感对话录入。")
        }
    }

    // MARK: - Helpers

    func credentialBinding(
        credentials: Binding<[String: ProviderCredentials]>,
        provider: String,
        keyPath: WritableKeyPath<ProviderCredentials, String>
    ) -> Binding<String> {
        Binding(
            get: { credentials.wrappedValue[provider]?[keyPath: keyPath] ?? "" },
            set: { newValue in
                var creds = credentials.wrappedValue
                var providerCreds = creds[provider] ?? ProviderCredentials()
                providerCreds[keyPath: keyPath] = newValue
                creds[provider] = providerCreds
                credentials.wrappedValue = creds
            }
        )
    }

    func byteString(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    // MARK: - Actions

    func addHotword() {
        let word = newHotword.trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty else { return }
        guard !configManager.hotwords.contains(word) else {
            newHotword = ""
            return
        }
        // First, not last: only the leading words reach the recognition model.
        configManager.hotwords.insert(word, at: 0)
        newHotword = ""
    }

    func removeHotword(_ word: String) {
        configManager.hotwords.removeAll { $0 == word }
    }

    func addRule() {
        let from = newRuleFrom.trimmingCharacters(in: .whitespaces)
        let to = newRuleTo.trimmingCharacters(in: .whitespaces)
        guard !from.isEmpty && !to.isEmpty else { return }

        insertRule(ReplacementRule(from: from, to: to))

        withAnimation {
            showNewRuleEditor = false
            newRuleFrom = ""
            newRuleTo = ""
        }
    }

    /// Rules run top to bottom, so a short one ("cloud") placed before a longer one
    /// ("cloud code") rewrites the text first and the longer rule never matches.
    /// Goes in front of any such rule; replaces an existing rule for the same words.
    private func insertRule(_ rule: ReplacementRule) {
        var rules = configManager.replacements.filter { $0.id != rule.id && $0.from != rule.from }
        let index = rules.firstIndex { rule.from.range(of: $0.from, options: .caseInsensitive) != nil }
        rules.insert(rule, at: index ?? rules.endIndex)
        configManager.replacements = rules
        lastTouchedRuleId = rule.id
    }

    func removeRule(_ rule: ReplacementRule) {
        configManager.replacements.removeAll { $0.id == rule.id }
    }

    func saveEdit(_ rule: ReplacementRule) {
        let from = editFrom.trimmingCharacters(in: .whitespaces)
        let to = editTo.trimmingCharacters(in: .whitespaces)
        guard !from.isEmpty && !to.isEmpty else { return }

        if configManager.replacements.contains(where: { $0.id == rule.id }) {
            insertRule(ReplacementRule(id: rule.id, from: from, to: to))
        }

        withAnimation {
            editingRuleId = nil
        }
    }
}
