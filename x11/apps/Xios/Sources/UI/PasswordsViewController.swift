import UIKit

/// iOS's own passwords for a desktop app. UIKit offers AutoFill only for real text
/// fields, and the desktop's fields are pixels to it, so the login is filled into the
/// two fields here (the Passwords key above the keyboard, then Face ID) and typed into
/// the desktop's focused field when asked. Nothing is kept or put on the clipboard.
final class PasswordsViewController: FormViewController, UITextFieldDelegate {
    private unowned let presentView: PresentView
    private lazy var user = textField("User name", keyboard: .emailAddress)
    private lazy var password = textField("Password")

    init(presentView: PresentView) {
        self.presentView = presentView
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var maxContentWidth: CGFloat { 520 }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "iOS Passwords"
        navigationItem.rightBarButtonItem = closeButtonItem()

        user.textContentType = .username
        password.textContentType = .password
        password.isSecureTextEntry = true
        [user, password].forEach {
            $0.delegate = self
            $0.heightAnchor.constraint(equalToConstant: 44).isActive = true
            stack.addArrangedSubview($0)
        }
        note("Put the cursor in the desktop's login field first. Here, tap Passwords above the keyboard, "
             + "then choose what to type into that field.")
        _ = row(title: "Type Name and Password", detail: "Name, Tab, password", symbol: "key.fill") {
            [weak self] in self?.type(name: true, password: true)
        }
        buttonRow([
            pill("Name Only") { [weak self] in self?.type(name: true, password: false) },
            pill("Password Only") { [weak self] in self?.type(name: false, password: true) },
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Without this, typing here would go to the desktop: the hardware keyboard is
        // read below UIKit, and a focused desktop field keeps raising the keyboard.
        presentView.keyboardTaken = true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        user.becomeFirstResponder()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        view.endEditing(true)
        presentView.keyboardTaken = false
    }

    func textFieldShouldReturn(_ field: UITextField) -> Bool {
        if field === user { password.becomeFirstResponder() } else { type(name: true, password: true) }
        return false
    }

    private func type(name: Bool, password typePassword: Bool) {
        let name = name ? user.text ?? "" : ""
        let secret = typePassword ? password.text ?? "" : ""
        guard !name.isEmpty || !secret.isEmpty else { return }
        dismiss(animated: true) { [weak presentView] in
            guard let view = presentView else { return }
            if !name.isEmpty { view.send(text: name) }
            if !name.isEmpty && !secret.isEmpty {
                view.send(keysym: 0xff09, ctrl: false, alt: false, shift: false)   // XK_Tab
                // The focus moves to the password field before the text arrives.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak view] in view?.send(text: secret) }
            } else if !secret.isEmpty {
                view.send(text: secret)
            }
        }
    }
}
