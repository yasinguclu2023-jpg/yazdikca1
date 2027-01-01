import SwiftUI
import Translation

struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var languagesReady: Bool?
    @State private var download: TranslationSession.Configuration?
    @State private var remindersAllowed = false
    @State private var trial = ""
    @FocusState private var trialFocused: Bool

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    step("Türkçe ve İngilizce paketini indir", done: languagesReady == true) {
                        Button("İndir") {
                            download = TranslationSession.Configuration(source: Direction.trToEn.source, target: Direction.trToEn.target)
                        }
                    }
                    step("Klavyeyi ve Tam Erişim'i aç", done: model.heartbeat?.fullAccess == true) {
                        Button("Ayarlar") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                    if model.heartbeat?.fullAccess != true {
                        Text("Ayarlar açılınca Klavyeler'e gir, Yazdıkça'yı ve Tam Erişime İzin Ver'i aç. Sonra aşağıdaki kutuya dokun, 🌐 tuşuna basılı tut ve Yazdıkça'yı seç.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    TextField("Burada dene: bugün hava çok güzel", text: $trial, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($trialFocused)
                } header: {
                    Text("Kurulum")
                } footer: {
                    Text("Yazdıkların telefondan çıkmaz. Çeviri Apple'ın telefon içi modeliyle yapılır, uygulama internete bağlanmaz.")
                }

                Section("Klavye") {
                    Toggle("Otomatik düzeltme", isOn: $model.settings.autocorrect)
                    Toggle("Tuş titreşimi", isOn: $model.settings.haptics)
                    Toggle("Tuş sesi", isOn: $model.settings.sound)
                }

                Section {
                    Picker("Günde kaç soru", selection: $model.settings.remindersPerDay) {
                        Text("Kapalı").tag(0)
                        ForEach(1...3, id: \.self) { Text("\($0)").tag($0) }
                    }
                    if model.settings.remindersPerDay > 0 && !remindersAllowed {
                        Button("Bildirimlere izin ver") {
                            Task {
                                remindersAllowed = await Reminders.askPermission()
                                model.planReminders()
                            }
                        }
                    }
                } header: {
                    Text("Hatırlatma")
                } footer: {
                    Text("Kaydettiğin kelimeler gün içinde soru olarak gelir. Gece bildirim gelmez.")
                }
            }
            .navigationTitle("Ayarlar")
            .translationTask(download) { session in
                try? await session.prepareTranslation()
                await checkLanguages()
            }
            .task {
                #if DEBUG
                // Sanal telefonda klavyeyi kendiliğinden açan deneme.
                if ProcessInfo.processInfo.arguments.contains("-klavyeDeneme") {
                    trial = "bugün hava çok güzel"
                    try? await Task.sleep(for: .seconds(2))
                    trialFocused = true
                }
                #endif
                remindersAllowed = await Reminders.isAllowed()
                // İndirme ve klavye açma iOS'ta gerçekleşir; sonucu ekrana yansıtmak için bakar.
                while !Task.isCancelled {
                    await checkLanguages()
                    model.reload()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    private func checkLanguages() async {
        let forward = await Translator.isInstalled(.trToEn)
        let backward = await Translator.isInstalled(.enToTr)
        languagesReady = forward && backward
    }

    private func step(_ title: String, done: Bool, @ViewBuilder action: () -> some View) -> some View {
        HStack {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? Color.accentColor : Color.secondary)
                .accessibilityLabel(done ? "Tamam" : "Yapılmadı")
            Text(title)
            Spacer()
            if !done { action().buttonStyle(.bordered) }
        }
    }
}
