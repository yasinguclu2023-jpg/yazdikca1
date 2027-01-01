import UIKit

@MainActor
protocol EmojiViewDelegate: AnyObject {
    func emojiView(didPick emoji: String)
    func emojiViewDidTapLetters()
    func emojiViewDidTapDelete()
}

final class EmojiView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    weak var delegate: EmojiViewDelegate?

    static let all = """
    😂❤️🤣👍😭🙏😘🥰😍😊🎉😁💕🥺😅🔥☺️🤦🤷🙄😆🤗😉🎂🤔👏🙂😳🥳😎👌💜😔💪✨💖👀😋😏😢👉💗😩💯🌹💞🎈💙😃😡💐😜🙈🤞😄🤤🙌🤪😀💋💀👇💔😌💓🤩🙃😬😱😴🤭😐🌞😒😇🌸😈🎶✌️🎊🥵😞💚☀️🖤💰😚👑🎁💥🙋☹️😑🥴👈💩✅👋🤮😤🤢🌟❗😥🌈💛😝😫😲🖕‼️🔴🌻🤯💃👊🤬🏃😕👁️⚡☕🍀💦⭐🦋🤨🌺😹🤘🌷💝💤🤝🐰😓💘🍻😟😣🧐😠🤠😻🌙😛🤙🙊☕🍕🍔🍺🍷⚽🎮🚗✈️🏠📍📷💻📱🎬🎵🐟🐶🐱🌊🏖️🇹🇷🇬🇧🇺🇸
    """.filter { !$0.isWhitespace }.map(String.init).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }

    private let layout = UICollectionViewFlowLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let letters = UIButton(type: .system)
    private let erase = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        grid.backgroundColor = .clear
        grid.showsHorizontalScrollIndicator = false
        grid.dataSource = self
        grid.delegate = self
        grid.register(EmojiCell.self, forCellWithReuseIdentifier: "emoji")
        letters.setTitle("ABC", for: .normal)
        letters.titleLabel?.font = .systemFont(ofSize: 16)
        letters.tintColor = Theme.text
        letters.addTarget(self, action: #selector(tapLetters), for: .touchUpInside)
        erase.setImage(UIImage(systemName: "delete.left"), for: .normal)
        erase.accessibilityLabel = "Sil"
        erase.tintColor = Theme.text
        erase.addTarget(self, action: #selector(tapDelete), for: .touchDown)
        [grid, letters, erase].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bar: CGFloat = 44
        grid.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - bar))
        letters.frame = CGRect(x: 0, y: bounds.height - bar, width: 72, height: bar)
        erase.frame = CGRect(x: bounds.width - 72, y: bounds.height - bar, width: 72, height: bar)
        let side = CGSize(width: bounds.width / 8, height: max(1, floor(grid.frame.height / 4)))
        if layout.itemSize != side {
            layout.itemSize = side
            layout.invalidateLayout()
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { Self.all.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "emoji", for: indexPath)
        (cell as? EmojiCell)?.label.text = Self.all[indexPath.item]
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        delegate?.emojiView(didPick: Self.all[indexPath.item])
    }

    @objc private func tapLetters() { delegate?.emojiViewDidTapLetters() }
    @objc private func tapDelete() { delegate?.emojiViewDidTapDelete() }
}

final class EmojiCell: UICollectionViewCell {
    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 29)
        label.textAlignment = .center
        label.frame = contentView.bounds
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }
}
