import AppKit
import Carbon.HIToolbox
import Foundation
import OTPCatcherCore
import SwiftUI

enum GmailStatus: Equatable, Sendable {
    case disconnected
    case connecting
    case connected
    case error(String)

    var menuLabel: String {
        switch self {
        case .disconnected: return "Gmail: not connected"
        case .connecting: return "Gmail: connecting…"
        case .connected: return "Gmail: watching"
        case .error(let message): return "Gmail: \(message)"
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var store: CodeStore
    @Published var gmailStatus: GmailStatus
    @Published var messagesStatus: MessagesStatus = .off
    @Published var messagesEnabled: Bool {
        didSet { UserDefaults.standard.set(messagesEnabled, forKey: "messagesEnabled") }
    }
    @Published var autoClearClipboard: Bool {
        didSet {
            UserDefaults.standard.set(autoClearClipboard, forKey: "autoClearClipboard")
            clipboard.autoClear = autoClearClipboard
        }
    }
    @Published var couponsEnabled: Bool {
        didSet { UserDefaults.standard.set(couponsEnabled, forKey: "couponsEnabled") }
    }
    @Published var pillEnabled: Bool {
        didSet { FillPrefs.pillEnabled = pillEnabled }
    }
    @Published var hotkeyEnabled: Bool {
        didSet {
            FillPrefs.hotkeyEnabled = hotkeyEnabled
            applyHotkey()
        }
    }
    @Published var hideFromCapture: Bool {
        didSet { FillPrefs.hideFromCapture = hideFromCapture }
    }
    @Published var hotKeyCode: UInt32
    @Published var hotKeyModifiers: UInt32
    @Published var clientIDField: String = ""
    @Published var clientSecretField: String = ""
    @Published var launchAtLogin: Bool
    @Published var lastPoll: Date?
    @Published var banner: String?

    var hasFreshCode: Bool {
        store.menuCodes.contains { !$0.isStale() && $0.age() < 120 }
    }

    private let auth = GmailAuth()
    private var gmailPoller: GmailPoller?
    private var messagesWatcher = MessagesWatcher()
    private let clipboard = ClipboardService()
    private var loopTask: Task<Void, Never>?
    private let couponHistoryKey = "recent.coupons.json"
    private let hotKey = HotKey()
    private let filler = Filler()
    private let pill = FillPill()

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "autoClearClipboard") == nil {
            defaults.set(true, forKey: "autoClearClipboard")
        }
        if defaults.object(forKey: "couponsEnabled") == nil {
            defaults.set(true, forKey: "couponsEnabled")
        }
        self.autoClearClipboard = defaults.bool(forKey: "autoClearClipboard")
        self.couponsEnabled = defaults.bool(forKey: "couponsEnabled")
        self.messagesEnabled = defaults.bool(forKey: "messagesEnabled")
        self.launchAtLogin = LaunchAtLoginService.isEnabled
        defaults.removeObject(forKey: "recent.codes.json")
        var store = CodeStore(
            codes: [],
            coupons: Self.loadCoupons(key: "recent.coupons.json")
        )
        store.pruneCoupons()
        self.store = store
        self.gmailStatus = .disconnected
        self.hotKeyCode = FillPrefs.hotKeyCode
        self.hotKeyModifiers = FillPrefs.hotKeyModifiers
        self.pillEnabled = FillPrefs.pillEnabled
        self.hideFromCapture = FillPrefs.hideFromCapture
        self.hotkeyEnabled = FillPrefs.hotkeyEnabled
        clipboard.autoClear = autoClearClipboard

        Task { await bootstrap() }
    }

    func bootstrap() async {
        if !KeyCombo.hasRequiredModifiers(hotKeyModifiers) {
            hotKeyCode = FillPrefs.hotKeyCode
            hotKeyModifiers = UInt32(controlKey | optionKey)
            FillPrefs.hotKeyCode = hotKeyCode
            FillPrefs.hotKeyModifiers = hotKeyModifiers
        }
        pill.onFill = { [weak self] code in
            self?.fill(code)
        }
        pill.onCopy = { [weak self] code in
            self?.copy(code)
        }
        applyHotkey()
        await auth.prepare()
        if let id = await auth.clientID() { clientIDField = id }
        if let secret = await auth.clientSecret() { clientSecretField = secret }
        if await auth.hasRefreshToken() {
            gmailStatus = .connected
            gmailPoller = GmailPoller(client: GmailClient(auth: auth))
        }
        startLoop()
    }

    func saveClientCredentials() {
        Task {
            do {
                try await auth.saveClient(id: clientIDField, secret: clientSecretField)
                banner = "OAuth client saved in Keychain."
            } catch {
                banner = error.localizedDescription
            }
        }
    }

    func importClientJSON(url: URL) {
        Task {
            do {
                let data = try Data(contentsOf: url)
                try await auth.importClientJSON(data)
                clientIDField = await auth.clientID() ?? clientIDField
                clientSecretField = await auth.clientSecret() ?? clientSecretField
                banner = "Imported OAuth client into Keychain."
            } catch {
                banner = "Could not import JSON: \(error.localizedDescription)"
            }
        }
    }

    func connectGmail() {
        Task {
            gmailStatus = .connecting
            do {
                try await auth.saveClient(id: clientIDField, secret: clientSecretField)
                try await auth.signIn()
                gmailPoller = GmailPoller(client: GmailClient(auth: auth))
                gmailStatus = .connected
                banner = "Gmail connected for luis.cielak@gmail.com."
            } catch {
                gmailStatus = .error(error.localizedDescription)
            }
        }
    }

    func disconnectGmail() {
        Task {
            await auth.disconnect()
            gmailPoller = nil
            gmailStatus = .disconnected
            banner = "Gmail disconnected. Tokens removed from Keychain."
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        if let error = LaunchAtLoginService.setEnabled(enabled) {
            banner = error
            launchAtLogin = LaunchAtLoginService.isEnabled
        } else {
            launchAtLogin = enabled
        }
    }

    func copy(_ code: CapturedCode) {
        clipboard.copy(code.value)
        banner = "Copied \(code.value)"
        pill.dismiss()
    }

    func fillLatest() {
        guard hotkeyEnabled else { return }
        var next = store
        next.pruneCodes()
        store = next
        guard let code = store.latestUnexpired() else {
            NSSound.beep()
            banner = "No code to fill"
            return
        }
        fill(code)
    }

    func fill(_ code: CapturedCode) {
        if filler.fill(code.value) {
            banner = "Filled \(code.value)"
            pill.dismiss()
        }
    }

    func captureHotkey(code: UInt32, modifiers: UInt32) {
        hotKeyCode = code
        hotKeyModifiers = modifiers
        FillPrefs.hotKeyCode = code
        FillPrefs.hotKeyModifiers = modifiers
        applyHotkey()
    }

    func applyHotkey() {
        guard hotkeyEnabled else {
            hotKey.unregister()
            return
        }
        if !hotKey.register(keyCode: hotKeyCode, modifiers: hotKeyModifiers, handler: { [weak self] in
            self?.fillLatest()
        }) {
            banner = "\(KeyCombo.display(keyCode: hotKeyCode, carbonModifiers: hotKeyModifiers)) is already used. Try another shortcut."
        }
    }

    func requestAccessibility() {
        Accessibility.presentOnboarding()
    }

    func copyCoupon(_ coupon: CapturedCoupon) {
        clipboard.copy(coupon.code)
        banner = "Copied \(coupon.code)"
    }

    func quit() {
        loopTask?.cancel()
        NSApp.terminate(nil)
    }

    private func startLoop() {
        loopTask?.cancel()
        loopTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.tick()
                try? await Task.sleep(for: .seconds(AppConstants.pollInterval))
            }
        }
    }

    private func tick() async {
        var codes: [IncomingCode] = []
        var coupons: [IncomingCoupon] = []

        if let poller = gmailPoller {
            do {
                let found = try await poller.poll()
                codes.append(contentsOf: found.codes)
                coupons.append(contentsOf: found.coupons)
                gmailStatus = .connected
            } catch {
                gmailStatus = .error(error.localizedDescription)
            }
        }

        if messagesEnabled {
            let result = await messagesWatcher.poll()
            messagesStatus = result.status
            codes.append(contentsOf: result.batch.codes)
            coupons.append(contentsOf: result.batch.coupons)
        } else {
            messagesStatus = .off
        }

        lastPoll = Date()
        var pruned = store
        pruned.pruneCodes()
        pruned.pruneCoupons()
        store = pruned
        for item in codes.sorted(by: { $0.date < $1.date }) {
            ingest(item)
        }
        if couponsEnabled {
            for item in coupons.sorted(by: { $0.date < $1.date }) {
                ingestCoupon(item)
            }
        }
    }

    private func ingest(_ item: IncomingCode) {
        let captured = CapturedCode(
            value: item.value,
            sender: item.sender,
            source: item.source,
            capturedAt: item.date
        )
        var next = store
        let added = next.insert(captured)
        store = next
        persistHistory()
        guard added, item.live else { return }
        clipboard.copy(item.value)
        NotificationService.notifyCode(sender: item.sender, value: item.value)
        if pillEnabled {
            let field = FocusedField.current()
            pill.present(captured, near: field.isEditable ? field.cocoaFrame : nil)
        }
    }

    private func ingestCoupon(_ item: IncomingCoupon) {
        let captured = CapturedCoupon(
            code: item.code,
            sender: item.sender,
            offer: item.offer,
            expiresAt: item.expiresAt,
            expiryText: item.expiryText,
            source: item.source,
            capturedAt: item.date
        )
        var next = store
        _ = next.insertCoupon(captured)
        store = next
        persistHistory()
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(store.menuCoupons) {
            UserDefaults.standard.set(data, forKey: couponHistoryKey)
        }
    }

    private static func loadCoupons(key: String) -> [CapturedCoupon] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([CapturedCoupon].self, from: data)) ?? []
    }
}
