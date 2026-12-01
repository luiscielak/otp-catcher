import AppKit
import OTPCatcherCore
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var appState: AppState
    @State private var copiedID: UUID?
    @State private var now = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            codes
            Divider()
            footer
        }
        .frame(width: 340)
        .onAppear { now = Date() }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { date in
            now = date
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("OTP Catcher")
                .font(.headline)
            Text("Codes are copied locally. Nothing leaves this Mac.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
    }

    @ViewBuilder
    private var codes: some View {
        let items = appState.store.menuCodes
        if items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("No codes yet")
                    .font(.subheadline.weight(.medium))
                Text("Connect Gmail in Settings. Keep this running and the next login code will land on your clipboard.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 0) {
                ForEach(items) { code in
                    Button {
                        appState.copy(code)
                        copiedID = code.id
                    } label: {
                        codeRow(code)
                    }
                    .buttonStyle(.plain)
                    if code.id != items.last?.id {
                        Divider().padding(.leading, 12)
                    }
                }
            }
        }
    }

    private func codeRow(_ code: CapturedCode) -> some View {
        let stale = code.isStale(from: now)
        return HStack(alignment: .center, spacing: 10) {
            Circle()
                .fill(stale ? Color.secondary.opacity(0.35) : Color.accentColor)
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(code.sender)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                    Text(code.ageLabel(from: now))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(code.value)
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                    Spacer()
                    Text(copiedID == code.id ? "Copied" : code.source.menuLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .opacity(stale ? 0.4 : 1)
        .help(stale ? "Older than 15 minutes — click to copy anyway" : "Click to copy \(code.value)")
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(appState.gmailStatus.menuLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(appState.messagesStatus.menuLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let banner = appState.banner {
                Text(banner)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                SettingsOpener()
                Spacer()
                Button("Quit") { appState.quit() }
                    .keyboardShortcut("q")
            }
            .padding(.top, 4)
        }
        .padding(12)
    }
}

private struct SettingsOpener: View {
    var body: some View {
        if #available(macOS 14, *) {
            SettingsLink {
                Text("Settings…")
            }
        } else {
            Button("Settings…") {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                if #available(macOS 14, *) {
                    NSApp.activate()
                } else {
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
        }
    }
}
