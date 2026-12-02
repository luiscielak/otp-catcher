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
            if appState.couponsEnabled {
                Divider()
                coupons
            }
            Divider()
            footer
        }
        .frame(width: 360)
        .onAppear { now = Date() }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { date in
            now = date
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("OTP Catcher")
                .font(.headline)
            Text("Codes stay in memory on this Mac. \(KeyCombo.display(keyCode: appState.hotKeyCode, carbonModifiers: appState.hotKeyModifiers)) fills the focused field.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
    }

    @ViewBuilder
    private var codes: some View {
        let items = appState.store.menuCodes
        sectionLabel("Codes")
        if items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("No login codes yet")
                    .font(.subheadline.weight(.medium))
                Text("The next verification code is copied automatically. Coupons stay in the section below — click those to copy.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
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

    @ViewBuilder
    private var coupons: some View {
        let items = appState.store.menuCoupons
        sectionLabel("Coupons")
        if items.isEmpty {
            Text("No coupons yet")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
        } else {
            VStack(spacing: 0) {
                ForEach(items) { coupon in
                    Button {
                        appState.copyCoupon(coupon)
                        copiedID = coupon.id
                    } label: {
                        couponRow(coupon)
                    }
                    .buttonStyle(.plain)
                    if coupon.id != items.last?.id {
                        Divider().padding(.leading, 12)
                    }
                }
            }
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 2)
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
                    if appState.hideFromCapture {
                        Text("Copy code · \(code.sender)")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    } else {
                        Text(code.value)
                            .font(.system(.body, design: .monospaced).weight(.semibold))
                    }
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
        .help(
            appState.hideFromCapture
                ? "Click to copy · \(code.sender)"
                : (stale ? "Older than 15 minutes — click to copy anyway" : "Click to copy \(code.value)")
        )
    }

    private func couponRow(_ coupon: CapturedCoupon) -> some View {
        let expired = coupon.isExpired(from: now)
        let detail = coupon.subtitle(from: now)
        return HStack(alignment: .center, spacing: 10) {
            Image(systemName: "tag")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 12)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(coupon.sender)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                    Text(copiedID == coupon.id ? "Copied" : coupon.source.menuLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(coupon.code)
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                if !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .opacity(expired ? 0.4 : 1)
        .help("Click to copy \(coupon.code). Coupons are not auto-copied.")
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
