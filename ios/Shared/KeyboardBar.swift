import SwiftUI
import UIKit

extension View {
    /// A bar over the keyboard, whichever field under this view brings it
    /// up, with a tick at its right that puts the keyboard away — the
    /// keyboard itself has nothing for that over a field of several lines,
    /// where Return only starts a new one. In the app's look rather than
    /// the system's: on stash's ground, the tick in black. Put on the root
    /// of a screen once; every field under it has the bar.
    func keyboardBar() -> some View {
        background(KeyboardBarInstaller().frame(width: 0, height: 0).allowsHitTesting(false))
    }
}

/// The keyboard, wherever it is up under a `keyboardBar`.
enum Keyboard {
    /// Puts it away: what the bar's tick does, and what a menu does before it
    /// drops, so that it is not behind the keyboard.
    static func hide() {
        KeyboardBar.shown?.responder?.resignFirstResponder()
    }
}

/// An empty view in the screen's hierarchy, for the window it is in: when a
/// field in that window takes the keyboard, it is given the bar.
private struct KeyboardBarInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> Installer { Installer() }
    func updateUIView(_ view: Installer, context: Context) {}

    final class Installer: UIView {
        private let bar = KeyboardBar()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            // The field says when it starts, with itself; the keyboard says
            // when it comes up, which is also when the first responder
            // changes from one field to another with the keyboard up.
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(began(_:)), name: UITextField.textDidBeginEditingNotification, object: nil)
            center.addObserver(self, selector: #selector(began(_:)), name: UITextView.textDidBeginEditingNotification, object: nil)
            center.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
        }

        required init?(coder: NSCoder) { fatalError() }

        @objc private func began(_ notification: Notification) {
            guard let field = notification.object as? UIView, field.window === window else { return }
            attach(to: field)
        }

        @objc private func keyboardWillShow() {
            guard let field = window?.firstResponder else { return }
            attach(to: field)
        }

        /// Hangs the bar under the field's keyboard — only a text field or
        /// view takes one — and remembers the field as what the tick puts away.
        private func attach(to field: UIView) {
            let had: UIView?
            switch field {
            case let text as UITextField:
                had = text.inputAccessoryView
                text.inputAccessoryView = bar
            case let text as UITextView:
                had = text.inputAccessoryView
                text.inputAccessoryView = bar
            default:
                return
            }
            bar.responder = field
            KeyboardBar.shown = bar
            if had !== bar { field.reloadInputViews() }
        }
    }
}

/// The bar itself: stash's ground, a hairline over it, the tick at the right.
final class KeyboardBar: UIView {
    static let height: CGFloat = 40
    /// The one over the keyboard now, for `Keyboard.hide`.
    static weak var shown: KeyboardBar?
    /// The field whose keyboard this is over.
    weak var responder: UIResponder?

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: Self.height))
        autoresizingMask = .flexibleWidth
        backgroundColor = UIColor(Stash.background)

        let line = UIView()
        line.backgroundColor = UIColor(white: 0.84, alpha: 1)
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)

        let tick = UIButton(type: .system)
        tick.setImage(UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)), for: .normal)
        tick.tintColor = .black
        tick.accessibilityLabel = String(localized: "Hide keyboard")
        tick.addTarget(self, action: #selector(done), for: .touchUpInside)
        tick.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tick)

        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: topAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: 1 / max(traitCollection.displayScale, 1)),
            tick.topAnchor.constraint(equalTo: topAnchor),
            tick.bottomAnchor.constraint(equalTo: bottomAnchor),
            tick.widthAnchor.constraint(equalToConstant: 48),
            // Its tick stands where the modal's own icons do, in from the edge.
            tick.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -(Compact.margin + Compact.inset - 16)),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func done() {
        responder?.resignFirstResponder()
    }
}

private extension UIView {
    /// The view in this one that has the keyboard, where one has.
    var firstResponder: UIView? {
        if isFirstResponder { return self }
        for view in subviews {
            if let found = view.firstResponder { return found }
        }
        return nil
    }
}
