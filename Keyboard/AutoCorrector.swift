import UIKit

/// iOS'un kendi yazım sözlüğüyle temkinli düzeltme.
@MainActor
final class AutoCorrector {
    private let checker = UITextChecker()
    private var ignored = Set(UserDefaults.standard.stringArray(forKey: "ignoredWords") ?? ["yasin"])

    private static let languages: [Direction: String] = {
        var found: [Direction: String] = [:]
        for direction in Direction.allCases {
            let code = direction.sourceCode
            found[direction] = UITextChecker.availableLanguages.first { $0 == code || $0.hasPrefix(code + "_") || $0.hasPrefix(code + "-") }
        }
        return found
    }()

    /// Cümle ortasında büyük harfle başlayan kelime özel isim sayılır, ona dokunulmaz.
    func correction(for typed: String, direction: Direction, startsSentence: Bool) -> String? {
        let locale = direction.sourceLocale
        if typed.first?.isUppercase == true && !startsSentence { return nil }
        guard typed != typed.uppercased(with: locale) else { return nil }
        let word = typed.lowercased(with: locale)
        guard word.count >= 3, !ignored.contains(word),
              let language = Self.languages[direction] else { return nil }
        let range = NSRange(location: 0, length: word.utf16.count)
        let wrong = checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: language)
        guard wrong.location != NSNotFound else { return nil }
        let guesses = checker.guesses(forWordRange: range, in: word, language: language) ?? []
        if direction == .trToEn {
            let known = TextTools.turkishVariants(of: word).filter { isKnown($0, language) }
            // Birden çok anlamlı hâli varsa sözlüğün öne koyduğu seçilir.
            if let pick = known.count == 1 ? known.first : guesses.first(where: known.contains) {
                return TextTools.matchCase(of: typed, to: pick, locale: locale)
            }
        }
        guard let guess = guesses.prefix(4).first(where: { TextTools.isSafeCorrection(typed: word, guess: $0, locale: locale) }) else { return nil }
        return TextTools.matchCase(of: typed, to: guess, locale: locale)
    }

    private func isKnown(_ word: String, _ language: String) -> Bool {
        checker.rangeOfMisspelledWord(in: word, range: NSRange(location: 0, length: word.utf16.count),
                                      startingAt: 0, wrap: false, language: language).location == NSNotFound
    }

    /// Kullanıcı düzeltmeyi geri aldı; bu kelimeye bir daha dokunma.
    func ignore(_ word: String, direction: Direction) {
        ignored.insert(word.lowercased(with: direction.sourceLocale))
        UserDefaults.standard.set(Array(ignored.prefix(500)), forKey: "ignoredWords")
    }
}
