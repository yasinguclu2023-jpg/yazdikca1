import Foundation
import Translation

extension Direction {
    var source: Locale.Language { Locale.Language(identifier: sourceCode) }
    var target: Locale.Language { Locale.Language(identifier: targetCode) }
}

/// Apple'ın telefon içi çevirisi. Hiçbir metin internete gönderilmez.
@MainActor
final class Translator {
    enum Failure: Error { case languagesMissing, unavailable }

    private var sessions: [Direction: TranslationSession] = [:]
    private var cache: [String: String] = [:]

    func translate(_ text: String, _ direction: Direction) async throws -> String {
        let key = direction.rawValue + text
        if let hit = cache[key] { return hit }
        let session = sessions[direction]
            ?? TranslationSession(installedSource: direction.source, target: direction.target)
        sessions[direction] = session
        do {
            let result = try await session.translate(text).targetText
            if cache.count > 200 { cache.removeAll() }
            cache[key] = result
            return result
        } catch {
            sessions[direction] = nil
            throw await Self.isInstalled(direction) ? Failure.unavailable : Failure.languagesMissing
        }
    }

    /// Takılan bir çeviriyi bırakıp temiz başlar.
    func reset() {
        sessions.values.forEach { $0.cancel() }
        sessions.removeAll()
    }

    static func isInstalled(_ direction: Direction) async -> Bool {
        await LanguageAvailability().status(from: direction.source, to: direction.target) == .installed
    }
}
