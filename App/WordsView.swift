import SwiftUI

struct WordsView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    let openSetup: () -> Void

    private var found: [SavedWord] {
        guard !query.isEmpty else { return model.words }
        return model.words.filter {
            $0.english.localizedStandardContains(query) || $0.turkish.localizedStandardContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.words.isEmpty {
                    empty
                } else {
                    list
                }
            }
            .navigationTitle("Kelimelerim")
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("Henüz kelime yok", systemImage: "text.book.closed")
        } description: {
            Text("Mesaj yazarken klavyenin üstündeki İngilizce cümlede bilmediğin kelimeye dokun, Kaydet'e bas. Kelime buraya düşer.")
        } actions: {
            if model.heartbeat == nil {
                Button("Klavyeyi kur", action: openSetup).buttonStyle(.borderedProminent)
            }
        }
    }

    private var list: some View {
        List {
            section("Öğreniliyor", found.filter { !$0.isLearned })
            section("Öğrenildi", found.filter(\.isLearned))
        }
        .searchable(text: $query, prompt: "Kelime ara")
        .refreshable { model.reload() }
        .overlay { if found.isEmpty { ContentUnavailableView.search(text: query) } }
    }

    @ViewBuilder
    private func section(_ title: String, _ words: [SavedWord]) -> some View {
        if !words.isEmpty {
            Section("\(title) (\(words.count))") {
                ForEach(words) { word in
                    WordRow(word: word)
                        .swipeActions {
                            Button("Sil", role: .destructive) { model.remove(word) }
                        }
                }
            }
        }
    }
}

private struct WordRow: View {
    let word: SavedWord

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(word.english).font(.headline)
                Text(word.turkish)
                if !word.sentence.isEmpty {
                    Text(word.sentence)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
            Spacer(minLength: 0)
            Button { Speaker.say(word.english) } label: {
                Image(systemName: "speaker.wave.2").frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(word.english) kelimesini dinle")
        }
    }
}
