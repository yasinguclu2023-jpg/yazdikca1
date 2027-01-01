import Foundation

/// Uygulama hangi Apple hesabıyla imzalandıysa o hesabın ortak anahtarlık gruplarını bulur.
/// Sideloadly kimliği kurulumda değiştirdiği için bu, koda sabit yazılamaz.
enum Provisioning {
    static let sharedSuffix = "com.yasinguclu.yazdikca.shared"

    static func accessGroups(profile: Data) -> [String] {
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil),
              let root = plist as? [String: Any] else { return [] }
        let entitlements = root["Entitlements"] as? [String: Any] ?? [:]
        let listed = entitlements["keychain-access-groups"] as? [String] ?? []
        var prefixes = (root["ApplicationIdentifierPrefix"] as? [String] ?? []) + (root["TeamIdentifier"] as? [String] ?? [])
        prefixes += listed.filter { $0.hasSuffix(".*") }.map { String($0.dropLast(2)) }
        var result: [String] = []
        for group in prefixes.map({ "\($0).\(sharedSuffix)" }) + listed where !result.contains(group) {
            result.append(group)
        }
        return result
    }
}
