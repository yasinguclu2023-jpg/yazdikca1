import Foundation

struct SavedWord: Codable, Identifiable, Equatable, Hashable {
    var id: String { english.lowercased(with: Locale(identifier: "en_US")) }
    var english: String
    var turkish: String
    var sentence: String
    var addedAt: Date
    /// Kaç aralık geçildi; `Review.intervals.count` olunca öğrenilmiş sayılır.
    var stage: Int = 0
    var dueAt: Date

    var isLearned: Bool { stage >= Review.intervals.count }

    init(english: String, turkish: String, sentence: String, now: Date = Date()) {
        self.english = english
        self.turkish = turkish
        self.sentence = String(sentence.prefix(240))
        self.addedAt = now
        self.dueAt = Review.date(afterDays: 1, from: now)
    }
}

/// Aralıklı tekrar: bilinen kelime gittikçe seyrek, bilinmeyen ertesi gün sorulur.
enum Review {
    static let intervals = [1, 3, 7, 14, 30, 60]

    static func date(afterDays days: Int, from now: Date) -> Date {
        now.addingTimeInterval(Double(days) * 86_400)
    }

    static func answer(_ word: SavedWord, correct: Bool, now: Date = Date()) -> SavedWord {
        var w = word
        if correct {
            w.stage = min(w.stage + 1, intervals.count)
            w.dueAt = w.isLearned ? .distantFuture : date(afterDays: intervals[w.stage], from: now)
        } else {
            w.stage = 0
            w.dueAt = date(afterDays: intervals[0], from: now)
        }
        return w
    }

    static func due(_ words: [SavedWord], now: Date = Date()) -> [SavedWord] {
        words.filter { !$0.isLearned && $0.dueAt <= now }.sorted { $0.dueAt < $1.dueAt }
    }
}

struct KeyboardSettings: Codable, Equatable {
    var autocorrect = true
    var sound = false
    var haptics = true
    var remindersPerDay = 2
}

/// Klavyenin uygulamaya bıraktığı iz: "çalışıyorum, Tam Erişim şu durumda".
struct Heartbeat: Codable, Equatable {
    var date: Date
    var fullAccess: Bool
}

struct PlannedReminder: Equatable {
    let date: Date
    let wordID: String
    let english: String
    let options: [String]
    let correctIndex: Int
}

enum ReminderPlanner {
    /// Tek kelime kayıtlıyken bile üç şık çıkabilsin diye yedek şıklar.
    static let fillers = ["pencere", "yavaşça", "toplantı", "denemek", "belki", "sessiz", "anahtar",
                          "yarın", "kolay", "gülmek", "sokak", "hatırlamak", "taze", "karar", "yorgun"]

    static func hours(perDay: Int) -> [Int] {
        switch perDay {
        case ...0: return []
        case 1: return [13]
        case 2: return [11, 18]
        default: return [10, 14, 19]
        }
    }

    static func plan<G: RandomNumberGenerator>(words: [SavedWord], perDay: Int, days: Int = 7,
                                               now: Date, calendar: Calendar, using rng: inout G) -> [PlannedReminder] {
        let queue = words.filter { !$0.isLearned }.sorted { $0.dueAt < $1.dueAt }
        guard !queue.isEmpty else { return [] }
        var result: [PlannedReminder] = []
        var next = 0
        for day in 0..<days {
            guard let base = calendar.date(byAdding: .day, value: day, to: now) else { continue }
            for hour in hours(perDay: perDay) {
                guard let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: base), date > now else { continue }
                let word = queue[next % queue.count]
                next += 1
                let (options, correct) = choices(for: word, among: words, using: &rng)
                result.append(PlannedReminder(date: date, wordID: word.id, english: word.english,
                                              options: options, correctIndex: correct))
            }
        }
        return result
    }

    static func choices<G: RandomNumberGenerator>(for word: SavedWord, among words: [SavedWord],
                                                  using rng: inout G) -> ([String], Int) {
        var others: [String] = []
        for candidate in words.map(\.turkish).shuffled(using: &rng) + fillers.shuffled(using: &rng)
        where candidate != word.turkish && !others.contains(candidate) {
            others.append(candidate)
            if others.count == 2 { break }
        }
        let index = Int.random(in: 0...others.count, using: &rng)
        others.insert(word.turkish, at: index)
        return (others, index)
    }
}
