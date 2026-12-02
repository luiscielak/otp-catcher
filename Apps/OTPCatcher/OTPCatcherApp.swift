import SwiftUI

@main
struct OTPCatcherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appState)
        } label: {
            MenuBarIcon(hasFreshCode: appState.hasFreshCode)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(appState)
                .frame(width: 460, height: 780)
        }
    }
}

private struct MenuBarIcon: View {
    let hasFreshCode: Bool

    var body: some View {
        Image(systemName: hasFreshCode ? "key.fill" : "key")
            .symbolRenderingMode(.hierarchical)
            .accessibilityLabel("OTP Catcher")
    }
}
