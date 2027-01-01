#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

enum KeyPage: Equatable, Hashable { case letters, numbers, symbols, emoji }

enum KeyKind: Equatable, Hashable {
    case char(String)
    case shift, delete, space, enter, globe
    case page(KeyPage)

    /// Bırakınca değil, basar basmaz çalışan tuşlar.
    var firesOnPress: Bool {
        switch self {
        case .shift, .delete, .page: return true
        case .char, .space, .enter, .globe: return false
        }
    }

    var isChar: Bool {
        if case .char = self { return true }
        return false
    }
}

struct PlacedKey: Equatable {
    let id: Int
    let row: Int
    let kind: KeyKind
    /// Tuşun kapladığı hücre; aradaki boşluk da hücreye dahildir.
    let cell: CGRect

    var cap: CGRect { cell.insetBy(dx: 3, dy: 5) }
}

enum KeyLayout {
    static let rowCount = 4

    static func rows(page: KeyPage, direction: Direction) -> [String] {
        switch page {
        case .letters:
            return direction == .trToEn
                ? ["qwertyuıopğü", "asdfghjklşi", "zxcvbnmöç"]
                : ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        case .numbers: return ["1234567890", "-/:;()₺&@\"", ".,?!'"]
        case .symbols: return ["[]{}#%^*+=", "_\\|~<>$£€•", ".,?!'"]
        case .emoji: return []
        }
    }

    static func keys(page: KeyPage, direction: Direction, size: CGSize, showsGlobe: Bool) -> [PlacedKey] {
        guard page != .emoji, size.width > 0, size.height > 0 else { return [] }
        let rows = rows(page: page, direction: direction)
        let h = size.height / CGFloat(rowCount)
        let unit = size.width / CGFloat(rows[0].count)
        var keys: [PlacedKey] = []

        func place(_ items: [(KeyKind, CGFloat)], row: Int, from x0: CGFloat) {
            var x = x0
            for (kind, width) in items {
                keys.append(PlacedKey(id: keys.count, row: row, kind: kind,
                                      cell: CGRect(x: x, y: CGFloat(row) * h, width: width, height: h)))
                x += width
            }
        }

        for row in 0...1 {
            let items = rows[row].map { (KeyKind.char(String($0)), unit) }
            place(items, row: row, from: (size.width - unit * CGFloat(items.count)) / 2)
        }

        let third = rows[2]
        let side = page == .letters ? (size.width - unit * CGFloat(third.count)) / 2 : size.width * 0.15
        let middle = (size.width - side * 2) / CGFloat(third.count)
        let left: KeyKind
        switch page {
        case .letters: left = .shift
        case .numbers: left = .page(.symbols)
        default: left = .page(.numbers)
        }
        place([(left, side)] + third.map { (KeyKind.char(String($0)), middle) } + [(.delete, side)], row: 2, from: 0)

        let small = size.width * 0.125
        let enter = size.width * 0.22
        var bottom: [(KeyKind, CGFloat)] = [(.page(page == .letters ? .numbers : .letters), small), (.page(.emoji), small)]
        if showsGlobe { bottom.append((.globe, small)) }
        bottom.append((.space, size.width - small * CGFloat(bottom.count) - enter))
        bottom.append((.enter, enter))
        place(bottom, row: 3, from: 0)
        return keys
    }

    /// Boşluğa basılsa da en yakın tuşu bulur.
    static func key(at point: CGPoint, in keys: [PlacedKey], height: CGFloat) -> PlacedKey? {
        guard height > 0 else { return nil }
        let row = min(rowCount - 1, max(0, Int(point.y / (height / CGFloat(rowCount)))))
        func distance(_ r: CGRect) -> CGFloat {
            point.x < r.minX ? r.minX - point.x : max(0, point.x - r.maxX)
        }
        return keys.filter { $0.row == row }.min { distance($0.cell) < distance($1.cell) }
    }
}

/// İki başparmakla hızlı yazarken parmaklar üst üste biner. Yeni bir tuşa basıldığında
/// henüz bırakılmamış önceki harf hemen yazılır; böylece harf kaybolmaz, sıra bozulmaz.
struct TouchTracker<ID: Hashable> {
    private struct Active { var key: PlacedKey; var done: Bool; let order: Int }
    private var active: [ID: Active] = [:]
    private var counter = 0

    var isEmpty: Bool { active.isEmpty }

    mutating func began(_ id: ID, on key: PlacedKey) -> [KeyKind] {
        var output: [KeyKind] = []
        for (other, touch) in active.sorted(by: { $0.value.order < $1.value.order }) where !touch.done {
            output.append(touch.key.kind)
            active[other]?.done = true
        }
        counter += 1
        active[id] = Active(key: key, done: key.kind.firesOnPress, order: counter)
        if key.kind.firesOnPress { output.append(key.kind) }
        return output
    }

    /// Parmak komşu harfe kaydıysa seçilen tuş değişir. Değiştiyse yeni tuşu döndürür.
    mutating func moved(_ id: ID, to key: PlacedKey) -> PlacedKey? {
        guard let touch = active[id], !touch.done, touch.key.id != key.id,
              touch.key.kind.isChar, key.kind.isChar else { return nil }
        active[id]?.key = key
        return key
    }

    mutating func ended(_ id: ID) -> KeyKind? {
        guard let touch = active.removeValue(forKey: id), !touch.done else { return nil }
        return touch.key.kind
    }

    mutating func cancelled(_ id: ID) { active[id] = nil }

    /// Dokunuş başka bir işe (imleç gezdirme) ayrıldı; bırakınca tuş yazmasın.
    mutating func consume(_ id: ID) -> Bool {
        guard let touch = active[id], !touch.done else { return false }
        active[id]?.done = true
        return true
    }

    func key(for id: ID) -> PlacedKey? { active[id]?.key }
}
