import UIKit

enum ShiftState { case off, once, locked }

@MainActor
protocol KeysViewDelegate: AnyObject {
    func keysViewDidPress()
    func keysView(didCommit kind: KeyKind)
    func keysViewRepeatDelete(wholeWord: Bool)
    func keysView(moveCursorBy offset: Int)
}

/// Bütün tuşları tek bir çok dokunuşlu alan olarak yönetir.
final class KeysView: UIView {
    weak var delegate: KeysViewDelegate?

    var page: KeyPage = .letters { didSet { if page != oldValue { rebuild() } } }
    var direction: Direction = .trToEn { didSet { if direction != oldValue { rebuild() } } }
    var showsGlobe = false { didSet { if showsGlobe != oldValue { rebuild() } } }
    var shift: ShiftState = .off { didSet { if shift != oldValue { refreshTitles() } } }
    var returnTitle = "⏎" { didSet { if returnTitle != oldValue { refreshTitles() } } }

    private var keys: [PlacedKey] = []
    private var caps: [Int: KeyCapView] = [:]
    private var tracker = TouchTracker<ObjectIdentifier>()
    private var highlighted: [ObjectIdentifier: Int] = [:]
    private var builtSize = CGSize.zero
    private let preview = PreviewBubble()
    private var deleteTask: Task<Void, Never>?
    private var cursorTask: Task<Void, Never>?
    private var cursorTouch: ObjectIdentifier?
    private var cursorX: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = UIColor(white: 0.5, alpha: 0.001)
        preview.isHidden = true
        addSubview(preview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != builtSize { rebuild() }
    }

    private func rebuild() {
        builtSize = bounds.size
        caps.values.forEach { $0.removeFromSuperview() }
        caps.removeAll()
        highlighted.removeAll()
        preview.isHidden = true
        keys = KeyLayout.keys(page: page, direction: direction, size: bounds.size, showsGlobe: showsGlobe)
        for key in keys {
            let cap = KeyCapView(frame: key.cap)
            caps[key.id] = cap
            insertSubview(cap, belowSubview: preview)
        }
        refreshTitles()
    }

    func display(_ character: String) -> String {
        shift == .off || page != .letters ? character : character.uppercased(with: direction.sourceLocale)
    }

    private func refreshTitles() {
        for key in keys {
            guard let cap = caps[key.id] else { continue }
            switch key.kind {
            case .char(let c): cap.show(title: display(c), size: 23)
            case .shift: cap.show(symbol: shift == .locked ? "capslock.fill" : shift == .once ? "shift.fill" : "shift", active: shift != .off)
            case .delete: cap.show(symbol: "delete.left")
            case .space: cap.show(title: "boşluk", size: 15, style: .key)
            case .enter: cap.show(title: returnTitle, size: 15, style: returnTitle == "⏎" ? .function : .accent)
            case .globe: cap.show(symbol: "globe")
            case .page(.letters): cap.show(title: "ABC", size: 15, style: .function)
            case .page(.numbers): cap.show(title: "123", size: 15, style: .function)
            case .page(.symbols): cap.show(title: "#+=", size: 15, style: .function)
            case .page(.emoji): cap.show(symbol: "face.smiling")
            }
        }
    }

    // MARK: Dokunma

    private func key(for touch: UITouch) -> PlacedKey? {
        KeyLayout.key(at: touch.location(in: self), in: keys, height: bounds.height)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            guard let key = key(for: touch) else { continue }
            let id = ObjectIdentifier(touch)
            highlight(id, key)
            delegate?.keysViewDidPress()
            for kind in tracker.began(id, on: key) { delegate?.keysView(didCommit: kind) }
            if key.kind == .delete { startDeleting() }
            if key.kind == .space { armCursor(id, x: touch.location(in: self).x) }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            if cursorTouch == id {
                let step: CGFloat = 9
                let moved = Int((touch.location(in: self).x - cursorX) / step)
                if moved != 0 {
                    cursorX += CGFloat(moved) * step
                    delegate?.keysView(moveCursorBy: moved)
                }
            } else if let key = key(for: touch), let newKey = tracker.moved(id, to: key) {
                highlight(id, newKey)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            let id = ObjectIdentifier(touch)
            let wasDelete = tracker.key(for: id)?.kind == .delete
            let kind = tracker.ended(id)
            finish(id, wasDelete: wasDelete)
            if let kind { delegate?.keysView(didCommit: kind) }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            let wasDelete = tracker.key(for: id)?.kind == .delete
            tracker.cancelled(id)
            finish(id, wasDelete: wasDelete)
        }
    }

    private func finish(_ id: ObjectIdentifier, wasDelete: Bool) {
        if wasDelete { stopDeleting() }
        cursorTask?.cancel()
        if cursorTouch == id {
            cursorTouch = nil
            setDimmed(false)
        }
        if let old = highlighted.removeValue(forKey: id) { caps[old]?.isPressed = false }
        if highlighted.isEmpty { preview.isHidden = true }
    }

    private func highlight(_ id: ObjectIdentifier, _ key: PlacedKey) {
        if let old = highlighted[id] { caps[old]?.isPressed = false }
        highlighted[id] = key.id
        caps[key.id]?.isPressed = true
        if case .char(let c) = key.kind {
            preview.show(display(c), above: key.cap, within: bounds)
        } else {
            preview.isHidden = true
        }
    }

    // MARK: Basılı tutma

    private func startDeleting() {
        deleteTask?.cancel()
        deleteTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            var count = 0
            while !Task.isCancelled, let self {
                let wholeWord = count > 18
                self.delegate?.keysViewRepeatDelete(wholeWord: wholeWord)
                count += 1
                try? await Task.sleep(for: .milliseconds(wholeWord ? 220 : 75))
            }
        }
    }

    func stopDeleting() {
        deleteTask?.cancel()
        deleteTask = nil
    }

    private func armCursor(_ id: ObjectIdentifier, x: CGFloat) {
        cursorTask?.cancel()
        cursorTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled, let self, self.tracker.consume(id) else { return }
            self.cursorTouch = id
            self.cursorX = x
            self.setDimmed(true)
        }
    }

    private func setDimmed(_ dimmed: Bool) {
        caps.values.forEach { $0.content.alpha = dimmed ? 0.15 : 1 }
    }
}

final class KeyCapView: UIView {
    enum Style { case key, function, accent }

    let content = UIView()
    private let label = UILabel()
    private let icon = UIImageView()
    private var style: Style = .key

    var isPressed = false { didSet { paint() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerRadius = 7
        layer.cornerCurve = .continuous
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        icon.contentMode = .center
        for view in [content, label, icon] { view.autoresizingMask = [.flexibleWidth, .flexibleHeight] }
        content.frame = bounds
        label.frame = bounds.insetBy(dx: 2, dy: 0)
        icon.frame = bounds
        addSubview(content)
        content.addSubview(label)
        content.addSubview(icon)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    func show(title: String, size: CGFloat, style: Style = .key) {
        label.text = title
        label.font = .systemFont(ofSize: size, weight: style == .accent ? .semibold : .regular)
        icon.image = nil
        self.style = style
        paint()
    }

    func show(symbol: String, active: Bool = false) {
        label.text = nil
        icon.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular))
        style = active ? .key : .function
        paint()
    }

    private func paint() {
        let base: UIColor
        switch style {
        case .key: base = Theme.key
        case .function: base = Theme.functionKey
        case .accent: base = Theme.accent
        }
        backgroundColor = isPressed ? Theme.pressed : base
        let tint = style == .accent && !isPressed ? Theme.onAccent : Theme.text
        label.textColor = tint
        icon.tintColor = tint
    }
}

/// Basılan harfin parmağın üstünde görünen büyük hâli.
final class PreviewBubble: UIView {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = Theme.preview
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 2)
        label.font = .systemFont(ofSize: 32)
        label.textAlignment = .center
        label.textColor = Theme.text
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    func show(_ text: String, above key: CGRect, within area: CGRect) {
        let width = max(46, key.width + 18), height: CGFloat = 52
        let x = min(max(2, key.midX - width / 2), area.width - width - 2)
        frame = CGRect(x: x, y: key.minY - height - 4, width: width, height: height)
        label.frame = bounds
        label.text = text
        isHidden = false
    }
}
