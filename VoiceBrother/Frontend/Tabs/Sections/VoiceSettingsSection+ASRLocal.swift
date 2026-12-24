import SwiftUI

extension VoiceSettingsSection {
    // MARK: - Recognition model

    var asrModelGroup: some View {
        SettingsGroup(title: "识别模型") {
            Picker("识别方式", selection: asrProviderSelection) {
                Text("本地").tag("local")
                Text("云端").tag("cloud")
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        } content: {
            if configManager.asrProviderType == "local" {
                localModelList
            } else {
                cloudASRContent
            }
            RowDivider()
            asrServiceRow
        }
    }

    /// 选「云端」只弹确认框，确认后才写配置——取消时正在跑的本地引擎不受影响。
    private var asrProviderSelection: Binding<String> {
        Binding(
            get: { showASRCloudConfirm ? "cloud" : configManager.asrProviderType },
            set: { newValue in
                guard newValue != configManager.asrProviderType else { return }
                if newValue == "cloud" {
                    showASRCloudConfirm = true
                } else {
                    configManager.asrProviderType = newValue
                    if !voiceService.state.isIdle { voiceService.stop() }
                }
            }
        )
    }

    @ViewBuilder private var localModelList: some View {
        ForEach(Array([ASRModel.terms, .large, .small, .apple].enumerated()), id: \.element.id) { index, model in
            if index > 0 { RowDivider() }
            ModelOptionRow(model: model, isSelected: configManager.model == model.rawValue) {
                configManager.model = model.rawValue
            }
        }
        .onChange(of: configManager.model) { _, newValue in
            guard newValue != previousModel else { return }
            // Also while downloading/loading, or the old choice wins when it finishes.
            let wasOn = voiceService.state != .stopped
            previousModel = newValue
            if wasOn {
                voiceService.stop()
                voiceService.autoStart()   // a missing model waits for the download button
            }
        }

        if configManager.model == ASRModel.apple.rawValue {
            RowDivider()
            appleLanguageOptions
        }
    }

    /// Whole-feature switch with load state, download progress and errors.
    private var asrServiceRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: "启用听写") {
                StatusLine(color: asrStatusDotColor, text: asrStatusText)
                if voiceService.startsWithoutDownload {
                    Toggle("启用听写", isOn: Binding(
                        get: { asrModelLoaded },
                        set: { $0 ? voiceService.start() : voiceService.stop() }
                    ))
                    .toggleStyle(CustomToggleStyle())
                    .labelsHidden()
                    .accessibilityLabel("启用听写")
                    .disabled(!permissionManager.status.voiceReady && !asrModelLoaded)
                } else if voiceService.state.isIdle {
                    LinkButton("下载模型") { voiceService.start() }
                        .disabled(!permissionManager.status.voiceReady)
                } else {
                    LinkButton("取消下载") { voiceService.stop() }
                }
            }

            if case .downloading = voiceService.state, let progress = voiceService.downloadProgress {
                VStack(spacing: 6) {
                    ProgressView(value: min(1, progress.fraction)).tint(theme.accent)
                    HStack {
                        Text(progress.percentageText)
                        Spacer()
                        Text("\(byteString(progress.downloaded)) / \(byteString(progress.total))")
                    }
                    .font(.vbSmall.monospacedDigit())
                    .foregroundColor(theme.textSecondary)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }

            if case .error(let message) = voiceService.state {
                ProblemNote(text: message)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
    }

    private var appleLanguageOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("识别语言").font(.vbBody).foregroundColor(theme.textPrimary)
                Spacer()
                Picker("识别语言", selection: $configManager.voiceInputLanguage) {
                    ForEach(VoiceInputLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }

            if let ready = appleLanguageAssetReady {
                StatusLine(color: ready ? theme.statusOK : theme.textTertiary,
                           text: ready ? "可用"
                                       : "首次使用时自动下载")
            }

            Text("专有名词较多时，建议使用其他模型")
                .font(.vbCaption)
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        // Probe on appear and on every language switch — a locale the
        // user just picked may well be the one that isn't installed.
        .task(id: configManager.voiceInputLanguage) {
            appleLanguageAssetReady = await AppleASREngine.modernAssetInstalled(
                forLanguage: configManager.voiceInputLanguage.asrLanguageHint)
        }
    }

    var asrStatusDotColor: Color {
        switch voiceService.state {
        case .ready, .recording, .transcribing: return theme.statusOK
        case .error: return theme.statusFail
        default: return theme.textTertiary
        }
    }

    var asrModelLoaded: Bool {
        switch voiceService.state {
        case .ready, .recording, .transcribing: return true
        default: return false
        }
    }

    var asrStatusText: String {
        switch voiceService.state {
        case .stopped: return voiceService.startsWithoutDownload ? "未开启" : "缺少模型"
        case .downloading: return "正在下载"
        case .loading: return "正在加载"
        case .ready, .recording, .transcribing: return "已就绪"
        case .error: return voiceService.startsWithoutDownload ? "加载失败" : "缺少模型"
        }
    }

    var isVolcano: Bool {
        configManager.cloudASRProvider == CloudASRProvider.volcanoASR.rawValue
    }
}
