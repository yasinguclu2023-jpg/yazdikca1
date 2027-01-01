import Foundation

// Linux'ta da çalışan mantık testleri: swiftc Core/*.swift Tests/main.swift -o t && ./t
nonisolated(unsafe) var failures = 0
func expect<T: Equatable>(_ got: T, _ want: T, _ name: String, line: Int = #line) {
    if got != want { failures += 1; print("✗ \(name) (satır \(line)): \(got) ≠ \(want)") }
}
let tr = Locale(identifier: "tr_TR"), en = Locale(identifier: "en_US")

// Kelimeler
expect(TextTools.tokens(in: "Hi, I'm  here 😀!").map(\.word), ["Hi", "I'm", "here", nil], "tokens")
expect(TextTools.lookupForm("Meeting", locale: en), "meeting", "lookup en")
expect(TextTools.lookupForm("I’m", locale: en), "I'm", "lookup I'm")
expect(TextTools.lookupForm("IŞIK", locale: tr), "ışık", "lookup tr")

// Çevrilecek bölüm
expect(TextTools.segment(before: "merhaba ", after: "", inserted: nil).text, "merhaba", "segment basit")
expect(TextTools.segment(before: "Hello there. nasılsın", after: "", inserted: "Hello there.").text, "nasılsın", "segment sonrası")
expect(TextTools.segment(before: "Hello there. nasılsın", after: "", inserted: "Hello there.").before, " nasılsın", "segment silinecek")
expect(TextTools.segment(before: "Hello there.", after: "", inserted: "Hello there.").text, "", "segment boş")
expect(TextTools.segment(before: "ld like to meet you tomorrow evening. olur mu", after: "", inserted: "Hi, I would like to meet you tomorrow evening.").text, "olur mu", "segment kırpılmış")
expect(TextTools.segment(before: "yeni mesaj", after: "", inserted: "Hello there.").text, "yeni mesaj", "segment yeni mesaj")

// Büyük harf
expect(TextTools.wantsCapital(before: "", style: .sentences), true, "cap boş")
expect(TextTools.wantsCapital(before: "Selam. ", style: .sentences), true, "cap nokta")
expect(TextTools.wantsCapital(before: "Selam.", style: .sentences), false, "cap boşluksuz")
expect(TextTools.wantsCapital(before: "Selam ", style: .sentences), false, "cap orta")
expect(TextTools.wantsCapital(before: "Selam\n", style: .sentences), true, "cap satır")
expect(TextTools.wantsCapital(before: "ali ", style: .words), true, "cap words")
expect(TextTools.wantsCapital(before: "", style: .none), false, "cap none")

// Düzeltme
func safe(_ a: String, _ b: String) -> Bool { TextTools.isSafeCorrection(typed: a, guess: b, locale: tr) }
expect(safe("cok", "çok"), true, "cok"); expect(safe("tesekkurler", "teşekkürler"), true, "tesekkurler")
expect(safe("slm", "sim"), false, "slm"); expect(safe("nbr", "nar"), false, "nbr")
expect(safe("gelyiorum", "geliyorum"), true, "yer değiştirme"); expect(safe("geliyrum", "geliyorum"), true, "eksik harf")
expect(safe("geliyorum", "geliyorum"), false, "aynı"); expect(safe("geliyorum", "biliyorum"), false, "uzak")
expect(safe("birsey", "bir şey"), false, "boşluklu öneri")
expect(TextTools.matchCase(of: "Cok", to: "çok", locale: tr), "Çok", "case"); expect(TextTools.matchCase(of: "Iyi", to: "iyi", locale: tr), "İyi", "case İ")
expect(TextTools.currentWord(before: "ben geliyo"), "geliyo", "current"); expect(TextTools.currentWord(before: "ben "), "", "current boş")
expect(TextTools.wordDeleteCount(before: "ben geldim "), 7, "kelime sil"); expect(TextTools.wordDeleteCount(before: ""), 1, "kelime sil boş")
expect(TextTools.wantsPeriod(before: "tamam "), true, "çift boşluk"); expect(TextTools.wantsPeriod(before: "tamam. "), false, "çift boşluk nokta"); expect(TextTools.wantsPeriod(before: " "), false, "çift boşluk baş")

expect(TextTools.turkishVariants(of: "disari").contains("dışarı"), true, "disari"); expect(TextTools.turkishVariants(of: "bugun").contains("bugün"), true, "bugun")
expect(TextTools.turkishVariants(of: "elma"), [], "varyant yok")

// Tekrar
let now = Date(timeIntervalSince1970: 1_800_000_000)
var w = SavedWord(english: "Meeting", turkish: "toplantı", sentence: "x", now: now)
expect(w.id, "meeting", "id")
for _ in 0..<Review.intervals.count { w = Review.answer(w, correct: true, now: now) }
expect(w.isLearned, true, "öğrenildi")
w = Review.answer(w, correct: false, now: now)
expect(w.stage, 0, "yanlış"); expect(w.dueAt, now.addingTimeInterval(86_400), "yarın")
expect(Review.answer(w, correct: true, now: now).dueAt, now.addingTimeInterval(3 * 86_400), "3 gün")
expect(Review.due([w], now: now).count, 0, "due değil"); expect(Review.due([w], now: now.addingTimeInterval(90_000)).count, 1, "due")
let round = try! JSONDecoder().decode([SavedWord].self, from: JSONEncoder().encode([w]))
expect(round, [w], "json")

// Hatırlatma planı
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Istanbul")!
var rng = SystemRandomNumberGenerator()
let plan = ReminderPlanner.plan(words: [w], perDay: 3, now: now, calendar: cal, using: &rng)
expect(plan.allSatisfy { $0.date > now && $0.options.count == 3 && Set($0.options).count == 3 && $0.options[$0.correctIndex] == "toplantı" }, true, "plan şıklar")
expect((18...21).contains(plan.count), true, "plan sayısı \(plan.count)")
expect(plan.allSatisfy { (8..<22).contains(cal.component(.hour, from: $0.date)) }, true, "gece yok")
expect(ReminderPlanner.plan(words: [], perDay: 3, now: now, calendar: cal, using: &rng).count, 0, "boş plan")
expect(ReminderPlanner.plan(words: [w], perDay: 0, now: now, calendar: cal, using: &rng).count, 0, "kapalı")

// Yerleşim
let size = CGSize(width: 390, height: 216)
for page in [KeyPage.letters, .numbers, .symbols] { for dir in Direction.allCases { for globe in [true, false] {
    let keys = KeyLayout.keys(page: page, direction: dir, size: size, showsGlobe: globe)
    for row in 0..<4 {
        let r = keys.filter { $0.row == row }
        for (a, b) in zip(r, r.dropFirst()) { expect(abs(a.cell.maxX - b.cell.minX) < 0.01, true, "bitişik") }
        expect(r.first!.cell.minX >= -0.01 && r.last!.cell.maxX <= 390.01, true, "taşma \(page) \(row)")
    }
    for k in keys { expect(KeyLayout.key(at: CGPoint(x: k.cell.midX, y: k.cell.midY), in: keys, height: 216)?.id, k.id, "isabet") }
} } }
let trKeys = KeyLayout.keys(page: .letters, direction: .trToEn, size: size, showsGlobe: false)
let letters = Set(trKeys.compactMap { k -> String? in if case .char(let c) = k.kind { return c }; return nil })
expect("abcçdefgğhıijklmnoöprsştuüvyzqwx".allSatisfy { letters.contains(String($0)) }, true, "Türk alfabesi tam")
expect(KeyLayout.key(at: CGPoint(x: -5, y: 70), in: trKeys, height: 216)?.kind, .char("a"), "kenar a")
expect(KeyLayout.key(at: CGPoint(x: 389, y: 300), in: trKeys, height: 216)?.kind, .enter, "kenar enter")

// Dokunma
func key(_ c: KeyKind) -> PlacedKey { trKeys.first { $0.kind == c }! }
var t = TouchTracker<Int>()
expect(t.began(1, on: key(.char("a"))), [], "a bastı"); expect(t.began(2, on: key(.char("b"))), [.char("a")], "b basınca a yazılır")
expect(t.ended(2), .char("b"), "b"); expect(t.ended(1), nil, "a iki kez yazılmaz"); expect(t.isEmpty, true, "boş")
_ = t.began(1, on: key(.char("a"))); expect(t.began(2, on: key(.shift)), [.char("a"), .shift], "shift'ten önce harf"); expect(t.ended(2), nil, "shift"); expect(t.ended(1), nil, "a")
_ = t.began(1, on: key(.char("a"))); expect(t.moved(1, to: key(.char("s")))?.kind, .char("s"), "kaydırma"); expect(t.moved(1, to: key(.shift)), nil, "shift'e kaymaz"); expect(t.ended(1), .char("s"), "s")
_ = t.began(1, on: key(.space)); expect(t.consume(1), true, "imleç"); expect(t.ended(1), nil, "imleç boşluk yazmaz")
_ = t.began(1, on: key(.delete)); expect(t.ended(1), nil, "sil"); _ = t.began(1, on: key(.char("a"))); t.cancelled(1); expect(t.ended(1), nil, "iptal")

// İmza profili
let profile = Data("çöp\u{0}<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>TeamIdentifier</key><array><string>ABC123</string></array><key>Entitlements</key><dict><key>keychain-access-groups</key><array><string>ABC123.*</string></array></dict></dict></plist>son".utf8)
expect(Provisioning.accessGroups(profile: profile), ["ABC123.com.yasinguclu.yazdikca.shared", "ABC123.*"], "gruplar")
expect(Provisioning.accessGroups(profile: Data()), [], "profil yok")

print(failures == 0 ? "TÜM TESTLER GEÇTİ" : "\(failures) HATA"); exit(failures == 0 ? 0 : 1)
