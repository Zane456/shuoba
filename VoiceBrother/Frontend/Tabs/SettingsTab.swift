import SwiftUI

struct GeneralTab: View {
    @EnvironmentObject private var permissionManager: PermissionManager

    @State private var permissionRefreshTimer: Timer?

    var body: some View {
        SettingsPage(title: "设置") {
            if !permissionManager.status.allGranted { PermissionsSection() }
            GeneralSettingsSection()
            AboutSection()
        }
        .onAppear {
            startPermissionRefreshTimer()
        }
        .onDisappear {
            permissionRefreshTimer?.invalidate()
            permissionRefreshTimer = nil
        }
    }

    private func startPermissionRefreshTimer() {
        permissionRefreshTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            permissionManager.recheckAll()
        }
    }
}
