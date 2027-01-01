import UIKit

@MainActor
protocol TranslationBarDelegate: AnyObject {
    func barDidTapDirection()
    func barDidTapAction(_ action: TranslationBar.Action)
    func bar(didTapWord word: String)
    func barDidTapSave()
    func barDidCloseCard()
}

/// Klavyenin üstündeki canlı çeviri şeridi.
final class TranslationBar: UIView {
    enum Action { case none, replace, undo, paste }

    weak var delegate: TranslationBarDelegate?

    private let directionButton = UIButton(type: .system)
    private let actionButton = UIButton(type: .system)
    private let scroll = UIScrollView()
    private let hint = UILabel()
    private var wordButtons: [UIButton] = []
    private var words: [String?] = []
    private var visibleCount = 0
    private var action: Action = .none

    private let card = UIView()
    private let cardClose = UIButton(type: .system)
    private let cardSave = UIButton(type: .system)
    private let cardText = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        directionButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .bold)
        directionButton.tintColor = Theme.accent
        directionButton.accessibilityHint = "Çeviri yönünü değiştirir"
        directionButton.addTarget(self, action: #selector(tapDirection), for: .touchUpInside)

        actionButton.tintColor = Theme.onAccent
        actionButton.backgroundColor = Theme.accent
        actionButton.layer.cornerRadius = 17
        actionButton.addTarget(self, action: #selector(tapAction), for: .touchUpInside)

        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true

        hint.font = .systemFont(ofSize: 14)
        hint.textColor = Theme.quiet
        hint.numberOfLines = 2
        hint.adjustsFontSizeToFitWidth = true
        hint.minimumScaleFactor = 0.75

        cardClose.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        cardClose.accessibilityLabel = "Geri"
        cardClose.tintColor = Theme.quiet
        cardClose.addTarget(self, action: #selector(tapClose), for: .touchUpInside)
        cardSave.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        cardSave.addTarget(self, action: #selector(tapSave), for: .touchUpInside)
        cardText.numberOfLines = 2
        cardText.adjustsFontSizeToFitWidth = true
        cardText.minimumScaleFactor = 0.7
        [cardClose, cardText, cardSave].forEach(card.addSubview)
        card.isHidden = true

        [directionButton, scroll, hint, actionButton, card].forEach(addSubview)
        setAction(.none)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    // MARK: İçerik

    func setDirection(_ direction: Direction) {
        directionButton.setTitle(direction.label, for: .normal)
        directionButton.accessibilityLabel = direction == .trToEn ? "Türkçeden İngilizceye" : "İngilizceden Türkçeye"
    }

    func setAction(_ newAction: Action) {
        action = newAction
        let symbol: String
        switch newAction {
        case .none: symbol = ""
        case .replace: symbol = "arrow.2.squarepath"; actionButton.accessibilityLabel = "Mesajı çevirisiyle değiştir"
        case .undo: symbol = "arrow.uturn.backward"; actionButton.accessibilityLabel = "Geri al"
        case .paste: symbol = "doc.on.clipboard"; actionButton.accessibilityLabel = "Kopyalanan metni çevir"
        }
        actionButton.isHidden = newAction == .none
        if newAction != .none {
            actionButton.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)), for: .normal)
        }
        setNeedsLayout()
    }

    func showHint(_ text: String) {
        hint.text = text
        hint.isHidden = false
        scroll.isHidden = true
    }

    func showTranslation(_ text: String) {
        let tokens = TextTools.tokens(in: text)
        hint.isHidden = true
        scroll.isHidden = false
        words = tokens.map(\.word)
        while wordButtons.count < tokens.count {
            let button = UIButton(type: .system)
            button.titleLabel?.font = .systemFont(ofSize: 19, weight: .medium)
            button.tintColor = Theme.text
            button.tag = wordButtons.count
            button.addTarget(self, action: #selector(tapWord(_:)), for: .touchUpInside)
            wordButtons.append(button)
            scroll.addSubview(button)
        }
        visibleCount = tokens.count
        for (index, button) in wordButtons.enumerated() {
            button.isHidden = index >= tokens.count
            guard index < tokens.count else { continue }
            UIView.performWithoutAnimation {
                button.setTitle(tokens[index].display, for: .normal)
                button.layoutIfNeeded()
            }
        }
        layoutWords()
        let overflow = scroll.contentSize.width - scroll.bounds.width
        scroll.setContentOffset(CGPoint(x: max(0, overflow), y: 0), animated: false)
    }

    // MARK: Kelime kartı

    enum SaveState { case hidden, canSave, saved }

    func showCard(word: String, meaning: String?, state: SaveState) {
        let text = NSMutableAttributedString(string: word, attributes: [
            .font: UIFont.systemFont(ofSize: 18, weight: .semibold), .foregroundColor: Theme.accent])
        text.append(NSAttributedString(string: "  " + (meaning ?? "…"), attributes: [
            .font: UIFont.systemFont(ofSize: 18), .foregroundColor: Theme.text]))
        cardText.attributedText = text
        cardSave.isHidden = state == .hidden
        cardSave.isEnabled = state == .canSave
        cardSave.setTitle(state == .saved ? "Kaydedildi" : "Kaydet", for: .normal)
        cardSave.tintColor = Theme.accent
        card.isHidden = false
        [directionButton, scroll, hint, actionButton].forEach { $0.alpha = 0 }
        setNeedsLayout()
    }

    func closeCard() {
        card.isHidden = true
        [directionButton, scroll, hint, actionButton].forEach { $0.alpha = 1 }
    }

    var isCardOpen: Bool { !card.isHidden }

    // MARK: Yerleşim

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        directionButton.frame = CGRect(x: 4, y: 0, width: 62, height: h)
        actionButton.frame = CGRect(x: bounds.width - 42, y: (h - 34) / 2, width: 34, height: 34)
        let right = action == .none ? bounds.width - 10 : actionButton.frame.minX - 8
        let middle = CGRect(x: 70, y: 0, width: max(0, right - 70), height: h)
        scroll.frame = middle
        hint.frame = middle
        layoutWords()
        card.frame = bounds
        cardClose.frame = CGRect(x: 2, y: 0, width: 44, height: h)
        let saveWidth: CGFloat = cardSave.isHidden ? 8 : 104
        cardSave.frame = CGRect(x: bounds.width - saveWidth, y: 0, width: saveWidth, height: h)
        cardText.frame = CGRect(x: 48, y: 0, width: max(0, bounds.width - 48 - saveWidth - 4), height: h)
    }

    private func layoutWords() {
        var x: CGFloat = 0
        for button in wordButtons.prefix(visibleCount) {
            let width = ceil(button.intrinsicContentSize.width) + 6
            button.frame = CGRect(x: x, y: 0, width: width, height: scroll.bounds.height)
            x += width
        }
        scroll.contentSize = CGSize(width: x, height: scroll.bounds.height)
    }

    // MARK: Dokunma

    @objc private func tapDirection() { delegate?.barDidTapDirection() }
    @objc private func tapAction() { delegate?.barDidTapAction(action) }
    @objc private func tapClose() { delegate?.barDidCloseCard() }
    @objc private func tapSave() { delegate?.barDidTapSave() }
    @objc private func tapWord(_ sender: UIButton) {
        guard words.indices.contains(sender.tag), let word = words[sender.tag] else { return }
        delegate?.bar(didTapWord: word)
    }
}
