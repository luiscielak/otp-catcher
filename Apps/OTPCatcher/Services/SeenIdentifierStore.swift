import Foundation
import OTPCatcherCore

/// Remembers message IDs we already processed. IDs only — never bodies.
struct SeenIdentifierStore {
    private let defaultsKey: String
    private let cap = 500
    private var ids: [String]
    private var set: Set<String>

    init(defaultsKey: String) {
        self.defaultsKey = defaultsKey
        let stored = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        self.ids = stored
        self.set = Set(stored)
    }

    func contains(_ id: String) -> Bool { set.contains(id) }

    mutating func insert(_ id: String) {
        guard set.insert(id).inserted else { return }
        ids.append(id)
        if ids.count > cap {
            let drop = ids.prefix(ids.count - cap)
            for old in drop { set.remove(old) }
            ids = Array(ids.suffix(cap))
        }
        UserDefaults.standard.set(ids, forKey: defaultsKey)
    }
}
