import AppKit
import Foundation
import OTPCatcherCore
import SwiftUI

enum GmailStatus: Equatable {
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
    private let historyKey = "recent.codes.json"

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "autoClearClipboard") == nil {
            defaults.set(true, forKey: "autoClearClipboard")
        }
        self.autoClearClipboard = defaults.bool(forKey: "autoClearClipboard")
        self.messagesEnabled = defaults.bool(forKey: "messagesEnabled")
        self.launchAtLogin = LaunchAtLoginService.isEnabled
        self.store = CodeStore(codes: Self.loadHistory(key: "recent.codes.json"))
        self.gmailStatus = .disconnected
        clipboard.autoClear = autoClearClipboard

        Task { await bootstrap() }
    }

    func bootstrap() async {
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
                let nanos = UInt64(AppConstants.pollInterval * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
            }
        }
    }

    private func tick() async {
        var batch: [IncomingCode] = []

        if let poller = gmailPoller {
            do {
                let found = try await poller.poll()
                batch.append(contentsOf: found)
                gmailStatus = .connected
            } catch {
                gmailStatus = .error(error.localizedDescription)
            }
        }

        if messagesEnabled {
            let result = await messagesWatcher.poll()
            messagesStatus = result.status
            batch.append(contentsOf: result.codes)
        } else {
            messagesStatus = .off
        }

        lastPoll = Date()
        for item in batch.sorted(by: { $0.date < $1.date }) {
            ingest(item)
        }
    }

    private func ingest(_ item: IncomingCode) {
        let captured = CapturedCode(
            value: item.value,
            sender: item.sender,
            source: item.source,
            capturedAt: item.date
        )
        let added = store.insert(captured)
        persistHistory()
        guard added, item.live else { return }
        clipboard.copy(item.value)
        NotificationService.notifyCode(sender: item.sender, value: item.value)
    }

    private func persistHistory() {
        let slice = Array(store.codes.prefix(AppConstants.menuLimit))
        if let data = try? JSONEncoder().encode(slice) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    private static func loadHistory(key: String) -> [CapturedCode] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([CapturedCode].self, from: data)) ?? []
    }
}
