import SwiftUI

/// Unified AI 大模型 API config card, shown on the 设置 page.
/// Voice input and meeting summary share one provider / API Key / Base URL;
/// each keeps its own model field. The on/off switches stay on the 语音
/// and 会议 pages — this card is config only, no enable toggle.
struct LLMConfigCard: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var theme: ThemeManager

    /// Result of the most recent 测试连接 tap. Reset whenever the provider or
    /// any credential field changes, so a stale "成功" never lingers.
    @State private var testState: TestState = .idle

    private enum TestState {
        case idle, testing
        case success(String)
        case failure(String)
    }

    private var isTesting: Bool {
        if case .testing = testState { return true }
        return false
    }

    private var selectedLLM: LLMProvider? {
        let p = LLMProvider(rawValue: configManager.llmProvider)
        return p == LLMProvider.none ? nil : p
    }

    var body: some View {
        SettingsGroup(title: "AI 服务") {
            VStack(alignment: .leading, spacing: 12) {
                FieldRow(label: "提供商") {
                    Picker("", selection: $configManager.llmProvider) {
                        ForEach(LLMProvider.allCases.filter { $0 != LLMProvider.none }) { provider in
                            Text(provider.displayName).tag(provider.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                    .onChange(of: configManager.llmProvider) { _, newProvider in
                        testState = .idle
                        if let provider = LLMProvider(rawValue: newProvider), provider != LLMProvider.none {
                            var creds = configManager.llmCredentials
                            if creds[newProvider] == nil {
                                creds[newProvider] = ProviderCredentials(
                                    baseURL: provider.defaultBaseURL,
                                    model: provider.defaultModel
                                )
                                configManager.llmCredentials = creds
                            }
                        }
                    }
                }

                if let provider = selectedLLM {
                    if provider.requiresAPIKey {
                        FieldRow(label: "API Key") {
                            SecureField("输入 API Key", text: credentialBinding(provider: provider.rawValue, keyPath: \.apiKey))
                                .fieldStyle()
                        }
                    }

                    FieldRow(label: "API 地址") {
                        TextField("https://…", text: credentialBinding(provider: provider.rawValue, keyPath: \.baseURL))
                            .fieldStyle()
                    }

                    FieldRow(label: "润色模型") {
                        TextField("官方模型 ID，如 glm-5-turbo", text: credentialBinding(provider: provider.rawValue, keyPath: \.model))
                            .fieldStyle()
                    }

                    FieldRow(label: "摘要模型") {
                        TextField("留空则和润色模型相同", text: credentialBinding(provider: provider.rawValue, keyPath: \.meetingModel))
                            .fieldStyle()
                    }

                    FieldRow(label: "连接测试") {
                        HStack(spacing: 8) {
                            Button {
                                runConnectionTest(provider: provider)
                            } label: {
                                HStack(spacing: 4) {
                                    if isTesting {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "bolt.horizontal.circle")
                                    }
                                    Text(isTesting ? "测试中…" : "测试连接")
                                }
                                .font(.vbCaption)
                            }
                            .buttonStyle(PressStyle())
                            .foregroundColor(theme.accent)
                            .disabled(isTesting)

                            testResultView
                            Spacer()
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - Helpers

    private func credentialBinding(
        provider: String,
        keyPath: WritableKeyPath<ProviderCredentials, String>
    ) -> Binding<String> {
        Binding(
            get: { configManager.llmCredentials[provider]?[keyPath: keyPath] ?? "" },
            set: { newValue in
                var creds = configManager.llmCredentials
                var providerCreds = creds[provider] ?? ProviderCredentials()
                providerCreds[keyPath: keyPath] = newValue
                creds[provider] = providerCreds
                configManager.llmCredentials = creds
                // Editing any field invalidates a prior test result.
                testState = .idle
            }
        )
    }

    // MARK: - Connection Test

    @ViewBuilder private var testResultView: some View {
        switch testState {
        case .idle, .testing:
            EmptyView()
        case .success(let msg):
            Label(msg, systemImage: "checkmark.circle.fill")
                .font(.vbCaption)
                .foregroundColor(theme.statusOK)
        case .failure(let msg):
            Label(msg, systemImage: "xmark.circle.fill")
                .font(.vbCaption)
                .foregroundColor(theme.statusFail)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Fire a minimal LLM call with the currently-entered credentials so the
    /// user can confirm API Key + Base URL + model ID actually work before
    /// relying on them. A wrong model ID surfaces here as an API error.
    private func runConnectionTest(provider: LLMProvider) {
        let creds = configManager.llmCredentials[provider.rawValue] ?? ProviderCredentials()
        if provider.requiresAPIKey,
           creds.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            testState = .failure("请先填写 API Key")
            return
        }
        testState = .testing
        Task {
            let tests = Self.connectionTestTargets(provider: provider, credentials: creds)
            for test in tests {
                var testCreds = creds
                testCreds.model = test.model
                let client = LLMClient(provider: provider, credentials: testCreds,
                                       userNotes: "", timeout: 20, maxTokens: 32)
                let reply: String
                do {
                    reply = try await client.call(
                        systemPrompt: "你是连接测试助手，收到消息后只回复 ok。",
                        userMessage: "ping"
                    )
                } catch LLMError.truncated {
                    continue  // 32-token cap hit: the model answered, the connection works
                } catch {
                    testState = .failure("\(test.label)失败：\(Self.shortError(error))")
                    return
                }
                if reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    testState = .failure("\(test.label) API 响应为空")
                    return
                }
            }
            testState = .success(tests.count > 1 ? "语音 / 录音连接成功" : "连接成功")
        }
    }

    private static func connectionTestTargets(
        provider: LLMProvider,
        credentials: ProviderCredentials
    ) -> [(label: String, model: String)] {
        let voiceModel = credentials.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedVoiceModel = voiceModel.isEmpty ? provider.defaultModel : voiceModel
        let meetingModel = credentials.meetingModel.trimmingCharacters(in: .whitespacesAndNewlines)

        var targets: [(label: String, model: String)] = [
            ("语音润色", resolvedVoiceModel)
        ]
        if !meetingModel.isEmpty, meetingModel != resolvedVoiceModel {
            targets.append(("录音摘要", meetingModel))
        }
        return targets
    }

    private static func shortError(_ error: Error) -> String {
        let raw = (error as? LLMError)?.errorDescription ?? error.localizedDescription
        return raw.count > 140 ? String(raw.prefix(140)) + "…" : raw
    }
}
