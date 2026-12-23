import SwiftUI

/// Unified history center. Internal segmented switch toggles between
/// voice transcription history (SQLite) and meeting markdown files.
struct HistoryTab: View {
    @EnvironmentObject private var configManager: ConfigManager
    @EnvironmentObject private var theme: ThemeManager

    @State private var selectedKind: Kind = .voice
    /// Guards the one-time `selectedKind` sync from `lastHistoryKind` so a
    /// manual segment switch isn't overridden on every re-appear.
    @State private var didInitKind = false

    private enum Kind: String, CaseIterable {
        case voice = "听写"
        case meeting = "录音"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "历史") {
                Picker("历史类型", selection: $selectedKind) {
                    ForEach(Kind.allCases, id: \.self) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                // Solid, or stars show through between the words.
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.sky.sky[0]))
                // It sits on the sky, which can be dark while the app is light.
                .environment(\.colorScheme, theme.sky.hasLightInk ? .dark : .light)
            }

            Group {
                switch selectedKind {
                case .voice:
                    VoiceHistoryView()
                case .meeting:
                    MeetingHistoryView(savePath: configManager.meetingSavePath)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            // One-time sync: open on whichever segment the most recently
            // completed task belongs to. Manual switches afterwards stand.
            guard !didInitKind else { return }
            selectedKind = configManager.lastHistoryKind == "meeting" ? .meeting : .voice
            didInitKind = true
        }
    }
}
