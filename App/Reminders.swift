import Foundation
import UserNotifications

enum Reminders {
    static func askPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func isAllowed() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized
    }

    /// Önümüzdeki 7 günün sorularını baştan kurar. Uygulama her kapandığında yenilenir.
    static func replan(words: [SavedWord], perDay: Int) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard perDay > 0, await isAllowed() else { return }
        var rng = SystemRandomNumberGenerator()
        let plan = ReminderPlanner.plan(words: words, perDay: perDay, now: Date(), calendar: .current, using: &rng)

        var categories = Set<UNNotificationCategory>()
        for (index, item) in plan.enumerated() {
            let actions = item.options.enumerated().map {
                UNNotificationAction(identifier: "option\($0.offset)", title: $0.element, options: [])
            }
            categories.insert(UNNotificationCategory(identifier: "quiz\(index)", actions: actions, intentIdentifiers: [], options: []))
        }
        center.setNotificationCategories(categories)

        for (index, item) in plan.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = item.english
            content.body = "Ne demekti? Basılı tut, cevabı seç."
            content.sound = .default
            content.categoryIdentifier = "quiz\(index)"
            content.userInfo = ["word": item.wordID, "correct": item.correctIndex, "answer": item.options[item.correctIndex]]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: "quiz\(index)", content: content, trigger: trigger))
        }
    }
}

/// Kilit ekranında seçilen cevabı işler, sonucu kısa bir bildirimle söyler.
final class QuizHandler: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let original = response.notification.request.content
        guard response.actionIdentifier.hasPrefix("option"),
              let chosen = Int(response.actionIdentifier.dropFirst("option".count)),
              let id = original.userInfo["word"] as? String,
              let correct = original.userInfo["correct"] as? Int,
              let answer = original.userInfo["answer"] as? String else {
            completionHandler()
            return
        }
        Store.answer(id: id, correct: chosen == correct)
        let reply = UNMutableNotificationContent()
        reply.title = chosen == correct ? "Doğru" : "Olmadı, yarın yine soracağım"
        reply.body = "\(original.title) = \(answer)"
        center.add(UNNotificationRequest(identifier: "answer", content: reply, trigger: nil)) { _ in completionHandler() }
    }
}
