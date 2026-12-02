import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showSecret = false

    var body: some View {
        Form {
            Section("Gmail") {
                Text("OTP Catcher polls Gmail every 12 seconds with gmail.readonly. Tokens live in the data-protection Keychain (team-signed) and are cached in memory after launch. Message bodies are never written to disk.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                TextField("OAuth client ID", text: $appState.clientIDField)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    if showSecret {
                        TextField("OAuth client secret", text: $appState.clientSecretField)
                            .textFieldStyle(.roundedBorder)
                    } else {
                        SecureField("OAuth client secret", text: $appState.clientSecretField)
                            .textFieldStyle(.roundedBorder)
                    }
                    Button(showSecret ? "Hide" : "Show") { showSecret.toggle() }
                }

                HStack {
                    Button("Save client") { appState.saveClientCredentials() }
                    Button("Import client_secret.json…") { importJSON() }
                }

                HStack {
                    Button("Connect Gmail") { appState.connectGmail() }
                        .disabled(appState.clientIDField.isEmpty || appState.gmailStatus == .connecting)
                    Button("Disconnect", role: .destructive) { appState.disconnectGmail() }
                        .disabled(appState.gmailStatus == .disconnected)
                }

                Text(appState.gmailStatus.menuLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Messages (SMS / iMessage)") {
                Toggle("Watch macOS Messages for codes", isOn: $appState.messagesEnabled)
                Text("Requires Full Disk Access. System Settings → Privacy & Security → Full Disk Access → add OTP Catcher, then quit and reopen the app. The Messages database is opened read-only; only recent IDs and extracted codes are kept.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(appState.messagesStatus.menuLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Open Full Disk Access settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                        _ = NSWorkspace.shared.open(url)
                    }
                }
            }

            Section("Coupons") {
                Toggle("Capture coupon and promo codes", isOn: $appState.couponsEnabled)
                Text("Ridge-style “use code GIFT10” mail is listed under Coupons. No notification and no auto-copy — click to copy. Kept for 30 days or until the stated expiry, up to 20. Login codes stay in Codes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Fill shortcut") {
                Toggle("⌃⌥V types the latest code into the focused field", isOn: $appState.hotkeyEnabled)
                HStack {
                    Text("Shortcut")
                    KeyRecorder(
                        keyCode: $appState.hotKeyCode,
                        carbonModifiers: $appState.hotKeyModifiers,
                        onCapture: { code, mods in
                            appState.captureHotkey(code: code, modifiers: mods)
                        }
                    )
                    .frame(width: 150, height: 28)
                }
                Toggle("Show a floating pill when a new code arrives", isOn: $appState.pillEnabled)
                Text("Filling into another app uses Accessibility — the same permission Raycast uses. Copying from this menu never needs it. The first time you press the shortcut or Fill, macOS will ask.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Allow Accessibility…") { appState.requestAccessibility() }
            }

            Section("Screen capture") {
                Toggle("Hide codes from screen capture", isOn: $appState.hideFromCapture)
                Text("On by default. The floating pill is excluded from screenshots and recordings. The Codes list shows “Copy code · sender” instead of digits; clicking still copies. Coupon codes stay visible.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Clipboard & login") {
                Toggle("Launch OTP Catcher at login", isOn: Binding(
                    get: { appState.launchAtLogin },
                    set: { appState.setLaunchAtLogin($0) }
                ))
                Text("Copy the app into /Applications and sign it with your Apple ID (Xcode → Signing) before enabling this. SMAppService is picky about unsigned builds in random folders.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Clear the clipboard after 2 minutes if it still holds the code", isOn: $appState.autoClearClipboard)
            }

            Section("Privacy") {
                Text("Read-only Gmail scope. No analytics. No network calls except Google OAuth + Gmail API. Login codes stay in memory for 12 hours and are never written to disk or logged. Coupons (code, sender, time, offer/expiry) sit in UserDefaults; OAuth secrets sit in Keychain. Message bodies are processed in memory and discarded.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let banner = appState.banner {
                Section {
                    Text(banner)
                        .font(.caption)
                }
            }
        }
        .formStyle(.grouped)
        .padding(8)
    }

    private func importJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose the Desktop OAuth client JSON from Google Cloud Console."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        appState.importClientJSON(url: url)
    }
}
