import SwiftUI

extension VoiceSettingsSection {
    // MARK: - Trigger Key

    var triggerKeyGroup: some View {
        SettingsGroup {
            SettingsRow(title: "听写按键") {
                Picker("听写按键", selection: $configManager.triggerKey) {
                    ForEach(TriggerKey.allCases) { key in
                        Text(key.displayName).tag(key.rawValue)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .onChange(of: configManager.triggerKey) { _, newValue in
                    guard newValue != previousTriggerKey else { return }
                    previousTriggerKey = newValue
                    // Hot-reload silently — no user-visible "restart service" prompt.
                    if asrModelLoaded {
                        voiceService.stop()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            voiceService.start()
                        }
                    }
                }
            }
        }
    }
}
