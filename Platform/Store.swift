import Foundation
import Security

/// Klavye ile uygulamanın ortak deposu. Ücretsiz Apple hesabında "App Group" verilmediği
/// için ortak anahtarlık (Keychain) kullanılır; veriler yalnızca bu telefonda durur.
enum Vault {
    private static let service = "com.yasinguclu.yazdikca"

    private static let groups: [String?] = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [nil] }
        return Provisioning.accessGroups(profile: data) + [nil]
    }()

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func read(_ account: String) -> Data? {
        var q = query(account)
        q[kSecMatchLimit as String] = kSecMatchLimitAll
        q[kSecReturnAttributes as String] = true
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let items = out as? [[String: Any]] else { return nil }
        let newest = items.max {
            ($0[kSecAttrModificationDate as String] as? Date ?? .distantPast)
                < ($1[kSecAttrModificationDate as String] as? Date ?? .distantPast)
        }
        return newest?[kSecValueData as String] as? Data
    }

    @discardableResult
    static func write(_ data: Data, account: String) -> Bool {
        for group in groups {
            var q = query(account)
            if let group { q[kSecAttrAccessGroup as String] = group }
            var status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
            if status == errSecItemNotFound {
                q[kSecValueData as String] = data
                q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
                status = SecItemAdd(q as CFDictionary, nil)
            }
            if status == errSecSuccess { return true }
        }
        return false
    }
}

enum Store {
    private static func load<T: Decodable>(_ type: T.Type, _ account: String) -> T? {
        Vault.read(account).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    @discardableResult
    private static func save<T: Encodable>(_ value: T, _ account: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return Vault.write(data, account: account)
    }

    static var words: [SavedWord] { load([SavedWord].self, "words") ?? [] }

    @discardableResult
    static func add(_ word: SavedWord) -> Bool {
        var all = words
        guard !all.contains(where: { $0.id == word.id }) else { return true }
        all.insert(word, at: 0)
        return save(all, "words")
    }

    static func remove(id: String) { save(words.filter { $0.id != id }, "words") }

    static func answer(id: String, correct: Bool) {
        save(words.map { $0.id == id ? Review.answer($0, correct: correct) : $0 }, "words")
    }

    static var settings: KeyboardSettings {
        get { load(KeyboardSettings.self, "settings") ?? KeyboardSettings() }
        set { save(newValue, "settings") }
    }

    static var heartbeat: Heartbeat? { load(Heartbeat.self, "heartbeat") }
    static func beat(fullAccess: Bool) { save(Heartbeat(date: Date(), fullAccess: fullAccess), "heartbeat") }
}
