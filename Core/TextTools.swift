import Foundation

/// Çeviri yönü.
enum Direction: String, Codable, CaseIterable, Hashable {
    case trToEn
    case enToTr

    var sourceCode: String { self == .trToEn ? "tr" : "en" }
    var targetCode: String { self == .trToEn ? "en" : "tr" }
    var flipped: Direction { self == .trToEn ? .enToTr : .trToEn }
    var label: String { self == .trToEn ? "TR→EN" : "EN→TR" }
    var sourceLocale: Locale { Locale(identifier: self == .trToEn ? "tr_TR" : "en_US") }
    var targetLocale: Locale { flipped.sourceLocale }
}

/// Saf metin işlemleri. UIKit'e bağlı değil, tek başına test edilebilir.
enum TextTools {

    // MARK: Çeviri çubuğundaki kelimeler

    struct Token: Equatable {
        /// Ekranda görünen parça (noktalama dahil).
        let display: String
        /// Dokununca aranacak kelime; yalnızca noktalama ya da emojiyse nil.
        let word: String?
    }

    static func tokens(in text: String) -> [Token] {
        text.split(whereSeparator: { $0.isWhitespace }).map {
            let raw = String($0)
            return Token(display: raw, word: cleanWord(raw))
        }
    }

    static func cleanWord(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: CharacterSet.letters.inverted)
        return trimmed.contains(where: { $0.isLetter }) ? trimmed : nil
    }

    /// Kelimenin sözlükte aranacak hâli: "Meeting" → "meeting", ama "I" → "I".
    static func lookupForm(_ word: String, locale: Locale) -> String {
        let straight = word.replacingOccurrences(of: "\u{2019}", with: "'")
        if locale.identifier.hasPrefix("en"), straight == "I" || straight.hasPrefix("I'") { return straight }
        return straight.lowercased(with: locale)
    }

    // MARK: Çevrilecek bölüm

    struct Segment: Equatable {
        let before: String
        let after: String

        var text: String { (before + after).trimmingCharacters(in: .whitespacesAndNewlines) }
        var leadingSpace: String { String((before + after).prefix(while: { $0.isWhitespace })) }
    }

    /// Kutudaki yazıdan çevrilecek kısmı ayırır. `inserted`, daha önce "Değiştir" ile
    /// yerleştirilmiş çeviridir; onun bittiği yere kadar olan kısım yeniden çevrilmez.
    static func segment(before: String, after: String, inserted: String?) -> Segment {
        guard let inserted, !inserted.isEmpty else { return Segment(before: before, after: after) }
        if let range = before.range(of: inserted, options: .backwards) {
            return Segment(before: String(before[range.upperBound...]), after: after)
        }
        // iOS bazen metnin yalnızca son bölümünü verir; çevirinin kuyruğunu ara.
        let tail = String(inserted.suffix(20))
        if tail.count == 20, let range = before.range(of: tail, options: .backwards) {
            return Segment(before: String(before[range.upperBound...]), after: after)
        }
        if !before.isEmpty, inserted.hasSuffix(before) { return Segment(before: "", after: after) }
        return Segment(before: before, after: after)
    }

    // MARK: Büyük harf

    enum CapStyle { case none, words, sentences, all }

    static func wantsCapital(before: String, style: CapStyle) -> Bool {
        switch style {
        case .none: return false
        case .all: return true
        case .words: return before.last.map { $0.isWhitespace } ?? true
        case .sentences:
            guard let last = before.last else { return true }
            if last.isNewline { return true }
            guard last.isWhitespace else { return false }
            guard let mark = before.last(where: { !$0.isWhitespace || $0.isNewline }) else { return true }
            return mark.isNewline || ".!?…".contains(mark)
        }
    }

    // MARK: Yazım düzeltme

    /// İmlecin hemen solundaki, yazılmakta olan kelime.
    static func currentWord(before: String) -> String {
        String(before.reversed().prefix(while: { $0.isLetter }).reversed())
    }

    static func foldTurkish(_ s: String) -> String {
        let map: [Character: Character] = ["ç": "c", "ğ": "g", "ı": "i", "ö": "o", "ş": "s", "ü": "u", "â": "a", "î": "i", "û": "u"]
        return String(s.map { map[$0] ?? $0 })
    }

    /// "disari" → "dışarı" gibi, Türkçe harfleri eksik yazılmış kelimenin olası hâlleri.
    static func turkishVariants(of word: String) -> [String] {
        let pairs: [Character: Character] = ["c": "ç", "g": "ğ", "i": "ı", "o": "ö", "s": "ş", "u": "ü"]
        let letters = Array(word)
        let spots = letters.indices.filter { pairs[letters[$0]] != nil }
        guard !spots.isEmpty, spots.count <= 7 else { return [] }
        return (1..<(1 << spots.count)).map { mask in
            var copy = letters
            for (bit, spot) in spots.enumerated() where mask & (1 << bit) != 0 { copy[spot] = pairs[letters[spot]]! }
            return String(copy)
        }
    }

    /// Öneri kullanıcıyı şaşırtmayacak kadar yakın mı?
    /// Türkçe karakter eksikleri (cok → çok) her zaman, tek harf hataları yalnızca
    /// uzun kelimelerde düzeltilir; "slm", "nbr" gibi kısaltmalara dokunulmaz.
    static func isSafeCorrection(typed: String, guess: String, locale: Locale) -> Bool {
        let a = typed.lowercased(with: locale), b = guess.lowercased(with: locale)
        guard a != b, !b.contains(" "), a.count >= 3 else { return false }
        if foldTurkish(a) == foldTurkish(b) { return true }
        return a.count >= 5 && a.first == b.first && isOneEditApart(Array(a), Array(b))
    }

    /// Bir ekleme, silme, değiştirme ya da komşu harf yer değiştirmesi.
    static func isOneEditApart(_ a: [Character], _ b: [Character]) -> Bool {
        if abs(a.count - b.count) > 1 { return false }
        var i = 0
        while i < min(a.count, b.count), a[i] == b[i] { i += 1 }
        let restA = Array(a[i...]), restB = Array(b[i...])
        if restA.isEmpty && restB.isEmpty { return false }
        if a.count > b.count { return Array(restA.dropFirst()) == restB }
        if a.count < b.count { return restA == Array(restB.dropFirst()) }
        if restA.dropFirst() == restB.dropFirst() { return true }
        return restA.count >= 2 && restA[0] == restB[1] && restA[1] == restB[0]
            && restA.dropFirst(2) == restB.dropFirst(2)
    }

    static func matchCase(of typed: String, to guess: String, locale: Locale) -> String {
        guard let first = typed.first, first.isUppercase, let g = guess.first else { return guess }
        return String(g).uppercased(with: locale) + guess.dropFirst()
    }

    /// Basılı tutunca kelime kelime silmek için kaç karakter silineceği.
    static func wordDeleteCount(before: String) -> Int {
        let trailing = before.reversed().prefix(while: { $0.isWhitespace }).count
        let word = before.dropLast(trailing).reversed().prefix(while: { !$0.isWhitespace }).count
        return max(1, trailing + word)
    }

    static func wantsPeriod(before: String) -> Bool {
        guard before.last == " " else { return false }
        guard let previous = before.dropLast().last else { return false }
        return previous.isLetter || previous.isNumber
    }
}
