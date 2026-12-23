import SwiftUI

struct VoiceTab: View {
    var body: some View {
        SettingsPage(title: "听写") { VoiceSettingsSection() }
    }
}
