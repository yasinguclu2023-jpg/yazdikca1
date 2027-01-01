import SwiftUI
import UserNotifications

@main
struct YazdikcaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            Group { if ProcessInfo.processInfo.arguments.contains("-klavyeDeneme") { TrialView().padding(.top, 60) } else { RootView() } }
                .environment(model)
                .tint(Color.accentColor)
                .environment(\.locale, Locale(identifier: "tr_TR"))
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { model.reload() }
            if newPhase == .background { model.planReminders() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    private let quizHandler = QuizHandler()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = quizHandler
        return true
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            WordsView(openSetup: { tab = 2 })
                .tabItem { Label("Kelimeler", systemImage: "text.book.closed") }
                .tag(0)
            PracticeView()
                .tabItem { Label("Tekrar", systemImage: "rectangle.on.rectangle.angled") }
                .badge(model.due.count)
                .tag(1)
            SetupView()
                .tabItem { Label("Ayarlar", systemImage: "keyboard") }
                .tag(2)
        }
        .onAppear { if model.heartbeat == nil { tab = 2 } }
    }
}
