import UIKit

enum Theme {
    private static func dynamic(_ light: UIColor, _ dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    static let accent = dynamic(UIColor(red: 0.03, green: 0.46, blue: 0.42, alpha: 1),
                                UIColor(red: 0.36, green: 0.82, blue: 0.74, alpha: 1))
    static let onAccent = dynamic(.white, UIColor(red: 0.02, green: 0.16, blue: 0.15, alpha: 1))
    static let key = dynamic(.white, UIColor(white: 1, alpha: 0.24))
    static let functionKey = dynamic(UIColor(white: 0.62, alpha: 0.42), UIColor(white: 1, alpha: 0.11))
    static let pressed = dynamic(UIColor(white: 0.78, alpha: 1), UIColor(white: 1, alpha: 0.42))
    static let preview = dynamic(.white, UIColor(white: 0.36, alpha: 1))
    static let text = UIColor.label
    static let quiet = UIColor.secondaryLabel
}
