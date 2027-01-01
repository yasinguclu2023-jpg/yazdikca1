import SwiftUI
import UIKit

final class TrialTextView: UITextView {
    let keyboard = KeyboardViewController()
    override var inputViewController: UIInputViewController? { keyboard }
}

struct TrialView: UIViewRepresentable {
    func makeUIView(context: Context) -> TrialTextView {
        let v = TrialTextView(frame: .zero, textContainer: nil)
        v.font = .systemFont(ofSize: 24)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            v.keyboard.view.translatesAutoresizingMaskIntoConstraints = false
            v.becomeFirstResponder()
            try? await Task.sleep(for: .seconds(2))
            for c in "bugun hava cok guzel disari cikalim mi" {
                v.keyboard.keysView(didCommit: c == " " ? .space : .char(String(c)))
                try? await Task.sleep(for: .milliseconds(60))
            }
            NSLog("KLV %@ %@", "\(v.keyboard.view.frame)", "\(String(describing: v.keyboard.view.superview?.frame))")
            try? await Task.sleep(for: .seconds(14))
            v.keyboard.bar.showTranslation("The weather is lovely today, shall we go out?")
            v.keyboard.bar.setAction(.replace)
            try? await Task.sleep(for: .seconds(10))
            v.keyboard.bar.showCard(word: "lovely", meaning: "çok hoş", state: .canSave)
            try? await Task.sleep(for: .seconds(10))
            v.keyboard.keysView(didCommit: .page(.emoji))
        }
        return v
    }
    func updateUIView(_ v: TrialTextView, context: Context) {}
}
