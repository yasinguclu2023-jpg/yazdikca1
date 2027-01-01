import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    private(set) var words: [SavedWord] = Store.words
    private(set) var heartbeat: Heartbeat? = Store.heartbeat
    var settings: KeyboardSettings = Store.settings {
        didSet {
            guard settings != oldValue else { return }
            Store.settings = settings
            if settings.remindersPerDay != oldValue.remindersPerDay { planReminders() }
        }
    }

    var due: [SavedWord] { Review.due(words) }

    func reload() {
        let newWords = Store.words, newHeartbeat = Store.heartbeat
        if newWords != words { words = newWords }
        if newHeartbeat != heartbeat { heartbeat = newHeartbeat }
    }

    func remove(_ word: SavedWord) {
        Store.remove(id: word.id)
        reload()
    }

    func answer(_ word: SavedWord, correct: Bool) {
        Store.answer(id: word.id, correct: correct)
        reload()
    }

    func planReminders() {
        let words = Store.words, perDay = settings.remindersPerDay
        Task { await Reminders.replan(words: words, perDay: perDay) }
    }
}

@MainActor
enum Speaker {
    private static let synthesizer = AVSpeechSynthesizer()

    static func say(_ english: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: english)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        synthesizer.speak(utterance)
    }
}
