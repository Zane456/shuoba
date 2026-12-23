import SwiftUI

/// 系统权限, on the 设置 page while something is missing.
struct PermissionsSection: View {
    @EnvironmentObject private var permissionManager: PermissionManager

    var body: some View {
        let status = permissionManager.status
        SettingsGroup(title: "系统权限") {
            row("辅助功能", "用于监听按键和输入文字", status.accessibility,
                permissionManager.openAccessibilitySettings)
            RowDivider()
            row("麦克风", "用于录制语音", status.microphone, permissionManager.openMicrophoneSettings)
            RowDivider()
            row("屏幕录制", "用于录制系统声音", status.screenRecording,
                permissionManager.openScreenRecordingSettings)
        }
    }

    @ViewBuilder
    private func row(_ title: String, _ subtitle: String, _ granted: Bool,
                     _ open: @escaping () -> Void) -> some View {
        if granted {
            ValueRow(title: title, subtitle: subtitle, value: "已授权")
        } else {
            SettingsRow(title: title, subtitle: subtitle) {
                Button("去授权", action: open).buttonStyle(CodexPrimaryButtonStyle(minHeight: 28))
            }
        }
    }
}

struct AboutSection: View {
    var body: some View {
        SettingsGroup(title: "关于") {
            SettingsRow(title: "说吧", subtitle: "版本 \(Self.currentVersion)") {
                AppIconImage(size: 40)
            }
        }
    }

    /// Minor version auto-increments by 1 every 7 days since the baseline,
    /// patch is the day within that week. Baseline: 2026-04-22 is 1.0.0.
    private static let currentVersion: String = {
        let calendar = Calendar(identifier: .gregorian)
        let baseline = DateComponents(calendar: calendar,
                                      year: 2026, month: 4, day: 22).date!
        let days = max(0, calendar.dateComponents([.day], from: baseline, to: Date()).day ?? 0)
        return "1.\(days / 7).\(days % 7)"
    }()
}
