import AudioToolbox
import UIKit

final class KeyboardViewController: UIInputViewController {
    let bar = TranslationBar()
    private let keysView = KeysView()
    private let emojiView = EmojiView()
    private let translator = Translator()
    private let corrector = AutoCorrector()
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    private var settings = KeyboardSettings()
    private var direction: Direction = .trToEn
    private var heightConstraint: NSLayoutConstraint?

    // Çeviri durumu
    private var typingTask: Task<Void, Never>?
    /// Sürmekte olan çevirinin numarası.
    private var activeRun: Int?
    private var needsAnotherRun = false
    private var runNumber = 0
    private var shownSource = ""
    private var shownTranslation = ""
    /// Çubuktaki yazının dili; pano çevirisinde yönün tersi olur.
    private var barDirection: Direction = .trToEn
    private var showsClipboard = false

    /// "Değiştir" ile mesaja yerleştirilen çeviri ve eski hâli.
    private var inserted: (original: String, translation: String)?
    private var canUndoReplace = false
    private var isReplacing = false

    private var card: SavedWord?
    private var cardRequest = 0
    private var lastCorrection: (typed: String, fixed: String)?
    private var lastSpace = Date.distantPast
    private var lastShiftTap = Date.distantPast

    private var barHeight: CGFloat { isLandscape ? 40 : 50 }
    private var keysHeight: CGFloat { isLandscape ? 160 : 216 }
    private var isLandscape: Bool {
        let size = UIScreen.main.bounds.size
        return size.width > size.height
    }

    // MARK: Yaşam döngüsü

    override func viewDidLoad() {
        super.viewDidLoad()
        direction = UserDefaults.standard.string(forKey: "direction").flatMap(Direction.init(rawValue:)) ?? .trToEn
        bar.delegate = self
        keysView.delegate = self
        emojiView.delegate = self
        emojiView.isHidden = true
        for child in [bar, emojiView, keysView] as [UIView] { view.addSubview(child) }
        inputView?.allowsSelfSizing = true
        let constraint = view.heightAnchor.constraint(equalToConstant: 270)
        constraint.priority = UILayoutPriority(999)
        constraint.isActive = true
        heightConstraint = constraint
        applyDirection()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        settings = Store.settings
        showsClipboard = false
        shownSource = ""
        keysView.showsGlobe = needsInputModeSwitchKey
        setPage(.letters)
        updateForField()
        contextChanged(immediately: true)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Ekran kenarındaki a, q, p gibi tuşların geç algılanmasını önler.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
        Store.beat(fullAccess: hasFullAccess)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        keysView.stopDeleting()
        typingTask?.cancel()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let total = barHeight + keysHeight + 4
        if heightConstraint?.constant != total { heightConstraint?.constant = total }
        bar.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: barHeight)
        let area = CGRect(x: 0, y: barHeight, width: view.bounds.width, height: max(0, view.bounds.height - barHeight - 4))
        keysView.frame = area.insetBy(dx: 3, dy: 0)
        emojiView.frame = area
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateForField()
        contextChanged()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        contextChanged()
    }

    // MARK: Metin kutusu

    private var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }
    private var after: String { textDocumentProxy.documentContextAfterInput ?? "" }
    private var segment: TextTools.Segment {
        TextTools.segment(before: before, after: after, inserted: inserted?.translation)
    }

    private func updateForField() {
        switch textDocumentProxy.returnKeyType ?? .default {
        case .send: keysView.returnTitle = "Gönder"
        case .search, .google, .yahoo: keysView.returnTitle = "Ara"
        case .go: keysView.returnTitle = "Git"
        case .done: keysView.returnTitle = "Bitti"
        case .next: keysView.returnTitle = "Sonraki"
        case .join: keysView.returnTitle = "Katıl"
        default: keysView.returnTitle = "⏎"
        }
        overrideUserInterfaceStyle = textDocumentProxy.keyboardAppearance == .dark ? .dark : .unspecified
    }

    private func contextChanged(immediately: Bool = false) {
        guard !isReplacing else { return }
        if before.isEmpty && after.isEmpty { inserted = nil; canUndoReplace = false }
        refreshShift()
        scheduleTranslation(immediately: immediately)
    }

    private func refreshShift() {
        guard keysView.shift != .locked else { return }
        let style: TextTools.CapStyle
        switch textDocumentProxy.autocapitalizationType ?? .sentences {
        case .none: style = .none
        case .words: style = .words
        case .allCharacters: style = .all
        default: style = .sentences
        }
        keysView.shift = TextTools.wantsCapital(before: before, style: style) ? .once : .off
    }

    private func setPage(_ page: KeyPage) {
        emojiView.isHidden = page != .emoji
        keysView.isHidden = page == .emoji
        if page != .emoji { keysView.page = page }
    }

    private func applyDirection() {
        keysView.direction = direction
        bar.setDirection(direction)
        barDirection = direction
        UserDefaults.standard.set(direction.rawValue, forKey: "direction")
    }

    // MARK: Canlı çeviri

    private func scheduleTranslation(immediately: Bool = false) {
        typingTask?.cancel()
        let source = segment.text
        if source.isEmpty {
            runNumber += 1
            shownSource = ""
            if showsClipboard { return }
            shownTranslation = ""
            closeCard()
            if canUndoReplace {
                bar.showHint("Çevirisi yazıldı. Gönder ya da yazmaya devam et.")
                bar.setAction(.undo)
            } else {
                bar.showHint(direction == .trToEn ? "Türkçe yaz, İngilizcesi burada çıksın" : "İngilizce yaz, Türkçesi burada çıksın")
                bar.setAction(textDocumentProxy.hasText ? .none : .paste)
            }
            return
        }
        showsClipboard = false
        canUndoReplace = false
        guard source != shownSource else { return }
        typingTask = Task { [weak self] in
            if !immediately { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await self?.translateTyped()
        }
    }

    private func translateTyped() async {
        // Aynı anda tek çeviri; yazmaya devam edildiyse bitince son hâli çevrilir.
        if activeRun != nil { needsAnotherRun = true; return }
        let source = segment.text
        guard !source.isEmpty, source != shownSource else { return }
        runNumber += 1
        let run = runNumber
        activeRun = run
        let watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self, self.activeRun == run else { return }
            self.translator.reset()
            self.activeRun = nil
            self.runNumber += 1
            self.shownSource = ""
        }
        do {
            let result = try await translator.translate(source, direction)
            if run == runNumber {
                shownSource = source
                shownTranslation = result
                barDirection = direction
                bar.showTranslation(result)
                bar.setAction(.replace)
            }
        } catch {
            if run == runNumber {
                shownSource = ""
                bar.showHint(message(for: error))
                bar.setAction(.none)
            }
        }
        watchdog.cancel()
        if activeRun == run { activeRun = nil }
        if needsAnotherRun, activeRun == nil {
            needsAnotherRun = false
            await translateTyped()
        }
    }

    private func message(for error: Error) -> String {
        if case Translator.Failure.languagesMissing = error {
            return "Yazdıkça uygulamasını aç, dil paketini indir"
        }
        return hasFullAccess ? "Çevrilemedi, yazmaya devam et" : "Ayarlar'dan Tam Erişim'i aç"
    }

    // MARK: Mesajı çevirisiyle değiştirme

    private func replaceWithTranslation() {
        let source = segment.text
        guard !source.isEmpty, !isReplacing else { return }
        Task { [weak self] in
            guard let self, let result = try? await self.translator.translate(source, self.direction) else { return }
            let part = self.segment
            guard part.text == source, !result.isEmpty else { return }
            let original = part.before + part.after
            let replacement = part.leadingSpace + result
            let after = part.after
            await self.swapText(original, for: replacement, steps: [after.count, after.utf16.count - after.count]) {
                self.inserted = (original, replacement)
                self.canUndoReplace = true
            }
        }
    }

    private func undoReplace() {
        guard let inserted, !isReplacing else { return }
        Task { [weak self] in
            await self?.swapText(inserted.translation, for: inserted.original, steps: [0]) {
                self?.inserted = nil
                self?.canUndoReplace = false
            }
        }
    }

    /// `old` metnini siler, yerine `new` yazar. Önce imleci metnin sonuna götürür;
    /// imlecin solunda gerçekten `old` yoksa hiçbir şey silmez.
    private func swapText(_ old: String, for new: String, steps: [Int], onSuccess: () -> Void) async {
        isReplacing = true
        typingTask?.cancel()
        let tail = String(old.suffix(40))
        for step in steps {
            if step > 0 {
                textDocumentProxy.adjustTextPosition(byCharacterOffset: step)
                try? await Task.sleep(for: .milliseconds(120))
            }
            if before.hasSuffix(tail) { break }
        }
        let found = before.hasSuffix(tail)
        if found {
            for _ in 0..<old.count { textDocumentProxy.deleteBackward() }
            textDocumentProxy.insertText(new)
            onSuccess()
            try? await Task.sleep(for: .milliseconds(120))
        }
        isReplacing = false
        contextChanged(immediately: true)
        if !found { bar.showHint("Değiştirilemedi. İmleci mesajın sonuna getir.") }
    }

    // MARK: Pano çevirisi

    private func translateClipboard() {
        guard hasFullAccess else { bar.showHint("Kopyalananı çevirmek için Tam Erişim gerekli"); return }
        guard let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            bar.showHint("Panoda metin yok. Önce mesajı kopyala.")
            return
        }
        let way = direction.flipped
        bar.showHint("Çevriliyor…")
        runNumber += 1
        let run = runNumber
        Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.translator.translate(String(text.prefix(1500)), way)
                guard run == self.runNumber else { return }
                self.showsClipboard = true
                self.barDirection = way
                self.shownTranslation = result
                self.bar.showTranslation(result)
            } catch {
                guard run == self.runNumber else { return }
                self.bar.showHint(self.message(for: error))
            }
        }
    }

    // MARK: Kelime kartı

    private func openCard(_ raw: String) {
        let way = barDirection
        let word = TextTools.lookupForm(raw, locale: way.targetLocale)
        let sentence = shownTranslation
        cardRequest += 1
        let request = cardRequest
        card = nil
        bar.showCard(word: word, meaning: nil, state: .hidden)
        Task { [weak self] in
            guard let self else { return }
            do {
                let meaning = try await self.translator.translate(word, way.flipped)
                guard request == self.cardRequest, self.bar.isCardOpen else { return }
                let isEnglish = way.targetCode == "en"
                let entry = SavedWord(english: isEnglish ? word : meaning, turkish: isEnglish ? meaning : word, sentence: sentence)
                self.card = entry
                let known = Store.words.contains { $0.id == entry.id }
                self.bar.showCard(word: word, meaning: meaning, state: known ? .saved : .canSave)
            } catch {
                guard request == self.cardRequest else { return }
                self.bar.showCard(word: word, meaning: self.message(for: error), state: .hidden)
            }
        }
    }

    private func closeCard() {
        cardRequest += 1
        card = nil
        bar.closeCard()
    }

    // MARK: Yazma

    private func write(_ text: String) {
        lastCorrection = nil
        textDocumentProxy.insertText(text)
    }

    private func correctBeforeSeparator() {
        lastCorrection = nil
        guard settings.autocorrect, textDocumentProxy.autocorrectionType != .no, after.first?.isLetter != true else { return }
        let word = TextTools.currentWord(before: before)
        guard let fixed = corrector.correction(
            for: word, direction: direction,
            startsSentence: TextTools.wantsCapital(before: String(before.dropLast(word.count)), style: .sentences)) else { return }
        for _ in 0..<word.count { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(fixed)
        lastCorrection = (word, fixed)
    }

    private func typeSeparator(_ text: String) {
        correctBeforeSeparator()
        let correction = lastCorrection
        textDocumentProxy.insertText(text)
        lastCorrection = correction.map { ($0.typed, $0.fixed + text) }
    }

    private func typeSpace() {
        let now = Date()
        if now.timeIntervalSince(lastSpace) < 0.6, TextTools.wantsPeriod(before: before) {
            lastSpace = .distantPast
            textDocumentProxy.deleteBackward()
            write(". ")
        } else {
            lastSpace = now
            typeSeparator(" ")
        }
        if keysView.page != .letters { setPage(.letters) }
    }

    private func deleteOnce() {
        if let fix = lastCorrection, before.hasSuffix(fix.fixed) {
            // Düzeltmenin hemen ardından silme: yazdığın hâline döner.
            let separator = String(fix.fixed.suffix(1))
            for _ in 0..<fix.fixed.count { textDocumentProxy.deleteBackward() }
            textDocumentProxy.insertText(fix.typed + separator)
            corrector.ignore(fix.typed, direction: direction)
        } else {
            textDocumentProxy.deleteBackward()
        }
        lastCorrection = nil
    }

    private func tapShift() {
        let now = Date()
        let isDouble = now.timeIntervalSince(lastShiftTap) < 0.35
        lastShiftTap = now
        if keysView.shift == .locked {
            keysView.shift = .off
        } else if isDouble {
            keysView.shift = .locked
        } else {
            keysView.shift = keysView.shift == .off ? .once : .off
        }
    }

    private func click() {
        if settings.haptics, hasFullAccess { haptic.impactOccurred(intensity: 0.6) }
        if settings.sound { AudioServicesPlaySystemSound(1104) }
    }
}

// MARK: - Tuşlar

extension KeyboardViewController: KeysViewDelegate {
    func keysViewDidPress() { click() }

    func keysView(didCommit kind: KeyKind) {
        guard !isReplacing else { return }
        switch kind {
        case .char(let character):
            let text = keysView.display(character)
            if ".,?!".contains(character) { typeSeparator(text) } else { write(text) }
            if character == "'" { setPage(.letters) }
            if keysView.shift == .once { keysView.shift = .off }
        case .space: typeSpace()
        case .enter: write("\n")
        case .delete: deleteOnce()
        case .shift: tapShift(); return
        case .globe: advanceToNextInputMode(); return
        case .page(let page): setPage(page); return
        }
        contextChanged()
    }

    func keysViewRepeatDelete(wholeWord: Bool) {
        guard !isReplacing, textDocumentProxy.hasText else { return }
        lastCorrection = nil
        for _ in 0..<(wholeWord ? TextTools.wordDeleteCount(before: before) : 1) { textDocumentProxy.deleteBackward() }
        click()
        contextChanged()
    }

    func keysView(moveCursorBy offset: Int) {
        lastCorrection = nil
        textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
    }
}

// MARK: - Emoji

extension KeyboardViewController: EmojiViewDelegate {
    func emojiView(didPick emoji: String) {
        guard !isReplacing else { return }
        click()
        write(emoji)
        contextChanged()
    }

    func emojiViewDidTapLetters() { setPage(.letters) }

    func emojiViewDidTapDelete() {
        guard !isReplacing else { return }
        click()
        deleteOnce()
        contextChanged()
    }
}

// MARK: - Çeviri çubuğu

extension KeyboardViewController: TranslationBarDelegate {
    func barDidTapDirection() {
        direction = direction.flipped
        applyDirection()
        shownSource = ""
        showsClipboard = false
        closeCard()
        contextChanged(immediately: true)
    }

    func barDidTapAction(_ action: TranslationBar.Action) {
        click()
        switch action {
        case .none: break
        case .replace: replaceWithTranslation()
        case .undo: undoReplace()
        case .paste: translateClipboard()
        }
    }

    func bar(didTapWord word: String) { openCard(word) }

    func barDidTapSave() {
        guard let card else { return }
        click()
        let meaning = barDirection.targetCode == "en" ? card.turkish : card.english
        let word = barDirection.targetCode == "en" ? card.english : card.turkish
        if Store.add(card) {
            bar.showCard(word: word, meaning: meaning, state: .saved)
        } else {
            bar.showCard(word: word, meaning: "kaydedilemedi, Tam Erişim'i aç", state: .hidden)
        }
    }

    func barDidCloseCard() { closeCard() }
}
