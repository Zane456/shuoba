import SwiftUI

extension VoiceSettingsSection {
    // MARK: - AI polish

    var polishGroup: some View {
        SettingsGroup(title: "AI 润色") {
            LLMSwitchRows(title: "输入前润色文字",
                          subtitle: "文字将发送至云端",
                          isOn: $configManager.cloudLLMEnabled)
            if configManager.cloudLLMEnabled {
                RowDivider()
                polishPromptEditor
            }
        }
        .sheet(isPresented: $showSavePolishPresetSheet) {
            savePolishPresetSheet
        }
    }

    private var polishPromptEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Text("润色要求").font(.vbBody).foregroundColor(theme.textPrimary)
                Spacer()

                Menu {
                    Section("内置预设") {
                        ForEach(PromptPreset.builtInPolishPresets) { preset in
                            Button(preset.name) { configManager.localLLMNotes = preset.prompt }
                        }
                    }
                    if !configManager.polishCustomPresets.isEmpty {
                        Section("我的预设") {
                            ForEach(configManager.polishCustomPresets.sorted(by: { $0.key < $1.key }), id: \.key) { name, prompt in
                                Button(name) { configManager.localLLMNotes = prompt }
                            }
                            Divider()
                            Menu("删除我的预设…") {
                                ForEach(configManager.polishCustomPresets.sorted(by: { $0.key < $1.key }), id: \.key) { name, _ in
                                    Button("删除 「\(name)」") {
                                        configManager.polishCustomPresets.removeValue(forKey: name)
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    Text("应用预设").font(.system(size: 12, weight: .medium)).foregroundColor(theme.accent)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                LinkButton("存为预设") {
                    newPolishPresetName = ""
                    showSavePolishPresetSheet = true
                }
                .disabled(configManager.localLLMNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            TextEditor(text: $configManager.localLLMNotes)
                .font(.vbCaption)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity, minHeight: 72, maxHeight: 110)
                .padding(.horizontal, 5)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.inputBackground))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(theme.border, lineWidth: 1))
                .overlay(alignment: .topLeading) {
                    if configManager.localLLMNotes.isEmpty {
                        Text("可选，用于指定文风")
                            .font(.vbCaption)
                            .foregroundColor(theme.textTertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var savePolishPresetSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("保存为润色预设")
                .font(.system(size: 13, weight: .semibold))
            Text("输入预设名称，下次可一键应用。同名将覆盖。")
                .font(.vbCaption)
                .foregroundColor(theme.textSecondary)
            TextField("预设名称（如：公众号-长文）", text: $newPolishPresetName)
                .fieldStyle()
                .onSubmit { savePolishPreset() }
            HStack {
                Spacer()
                Button("取消") { showSavePolishPresetSheet = false }
                    .keyboardShortcut(.cancelAction)
                Button("保存") { savePolishPreset() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(newPolishPresetName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
        // Sheet runs in its own window — pin the tint so the default "保存"
        // button and the text-field focus ring stay app-blue, not system accent.
        .tint(theme.accent)
    }

    private func savePolishPreset() {
        let name = newPolishPresetName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        configManager.polishCustomPresets[name] = configManager.localLLMNotes
        showSavePolishPresetSheet = false
    }
}
