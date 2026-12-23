import SwiftUI

extension VoiceSettingsSection {
    // MARK: - Cloud ASR Model

    var cloudASRContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            FieldRow(label: "提供商") {
                Picker("", selection: $configManager.cloudASRProvider) {
                    ForEach(CloudASRProvider.allCases.filter { $0.isImplemented }) { provider in
                        Text(provider.displayName).tag(provider.rawValue)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .onChange(of: configManager.cloudASRProvider) { _, newProvider in
                    if let provider = CloudASRProvider(rawValue: newProvider) {
                        var creds = configManager.cloudASRCredentials
                        if creds[newProvider] == nil {
                            creds[newProvider] = ProviderCredentials(
                                baseURL: provider.defaultBaseURL,
                                model: provider.defaultModel
                            )
                            configManager.cloudASRCredentials = creds
                        }
                    }
                    if asrModelLoaded {
                        voiceService.stop()
                    }
                }
            }

            FieldRow(label: isVolcano ? "App ID" : "API Key") {
                if isVolcano {
                    TextField("应用 ID", text: credentialBinding(
                        credentials: $configManager.cloudASRCredentials,
                        provider: configManager.cloudASRProvider,
                        keyPath: \.apiKey
                    ))
                    .fieldStyle()
                } else {
                    SecureField("输入 API Key", text: credentialBinding(
                        credentials: $configManager.cloudASRCredentials,
                        provider: configManager.cloudASRProvider,
                        keyPath: \.apiKey
                    ))
                    .fieldStyle()
                }
            }

            FieldRow(label: isVolcano ? "Access Token" : "API 地址") {
                if isVolcano {
                    // Volcano's access token is a secret → mask it.
                    SecureField("访问令牌", text: credentialBinding(
                        credentials: $configManager.cloudASRCredentials,
                        provider: configManager.cloudASRProvider,
                        keyPath: \.baseURL
                    ))
                    .fieldStyle()
                } else {
                    // Base URL is not a secret — keep it visible so users can
                    // verify their paste matches the expected endpoint.
                    TextField("https://…", text: credentialBinding(
                        credentials: $configManager.cloudASRCredentials,
                        provider: configManager.cloudASRProvider,
                        keyPath: \.baseURL
                    ))
                    .fieldStyle()
                }
            }

            FieldRow(label: isVolcano ? "识别模型" : "模型") {
                TextField(isVolcano ? "volc.seedasr.sauc.duration" : "模型名称", text: credentialBinding(
                    credentials: $configManager.cloudASRCredentials,
                    provider: configManager.cloudASRProvider,
                    keyPath: \.model
                ))
                .fieldStyle()
            }
        }
        .padding(16)
    }
}
