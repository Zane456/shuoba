import ServiceManagement
import SwiftUI

/// 开机自动启动. The system owns this setting, so it is read from there each time.
struct LaunchRow: View {
    @State private var status = SMAppService.mainApp.status
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ToggleRow(title: "开机自动启动",
                      isOn: Binding(get: { status == .enabled }, set: update))
            if let note = failure ?? (status == .requiresApproval
                ? "请在「系统设置 → 通用 → 登录项」中允许「说吧」" : nil) {
                ProblemNote(text: note)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
        .onAppear { status = SMAppService.mainApp.status }
    }

    private func update(_ enabled: Bool) {
        failure = nil
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            failure = "设置失败，\(error.localizedDescription)"
        }
        status = SMAppService.mainApp.status
    }
}
