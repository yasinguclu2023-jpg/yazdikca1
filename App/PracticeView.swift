import SwiftUI

struct PracticeView: View {
    @Environment(AppModel.self) private var model
    /// Zamanı gelmeden çalışılmak istenen kelimeler.
    @State private var extra: [SavedWord] = []
    @State private var revealed = false
    @State private var drag: CGFloat = 0

    private var current: SavedWord? { model.due.first ?? extra.first }

    var body: some View {
        NavigationStack {
            Group {
                if let word = current {
                    card(word)
                } else {
                    done
                }
            }
            .navigationTitle("Tekrar")
        }
    }

    private var done: some View {
        ContentUnavailableView {
            Label(model.words.isEmpty ? "Tekrar edecek kelime yok" : "Bugünlük tamam", systemImage: "checkmark.circle")
        } description: {
            Text(model.words.isEmpty
                 ? "Klavyede kaydettiğin kelimeler ertesi gün burada sorulur."
                 : "Kelimeler unutmaya yakın olduğun gün geri gelir.")
        } actions: {
            let open = model.words.filter { !$0.isLearned }
            if !open.isEmpty {
                Button("Yine de çalış") { extra = Array(open.shuffled().prefix(10)) }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func card(_ word: SavedWord) -> some View {
        VStack(spacing: 24) {
            Spacer()
            VStack(spacing: 14) {
                Text(word.english).font(.system(.largeTitle, weight: .bold))
                if !word.sentence.isEmpty {
                    Text(word.sentence).foregroundStyle(.secondary)
                }
                Button { Speaker.say(word.english) } label: {
                    Label("Dinle", systemImage: "speaker.wave.2")
                }
                .buttonStyle(.bordered)
                Divider().padding(.vertical, 6)
                Text(revealed ? word.turkish : "Anlamı görmek için dokun")
                    .font(revealed ? .title2.weight(.semibold) : .body)
                    .foregroundStyle(revealed ? .primary : .secondary)
                    .frame(minHeight: 40)
            }
            .multilineTextAlignment(.center)
            .padding(28)
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 24))
            .offset(x: drag)
            .rotationEffect(.degrees(Double(drag) / 28))
            .onTapGesture { withAnimation(.snappy) { revealed = true } }
            .gesture(
                DragGesture()
                    .onChanged { drag = $0.translation.width }
                    .onEnded { value in
                        if abs(value.translation.width) > 110 {
                            answer(word, correct: value.translation.width > 0)
                        } else {
                            withAnimation(.snappy) { drag = 0 }
                        }
                    }
            )
            Spacer()
            HStack(spacing: 12) {
                Button { answer(word, correct: false) } label: {
                    Text("Bilmiyorum").frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.bordered)
                Button { answer(word, correct: true) } label: {
                    Text("Biliyorum").frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
    }

    private func answer(_ word: SavedWord, correct: Bool) {
        extra.removeAll { $0.id == word.id }
        model.answer(word, correct: correct)
        revealed = false
        drag = 0
    }
}
