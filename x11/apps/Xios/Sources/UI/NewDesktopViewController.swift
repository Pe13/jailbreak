import UIKit

/// The + New Desktop sheet: pick a desktop and a screen size, with the memory
/// estimate in front of you. One desktop per preset: when one is already up the
/// primary action opens it instead of starting a second.
///
/// The desktops are the ones xios-session lists (SessionManager.presetList, kind
/// `desktop`). Installed ones can be picked; the others are listed underneath
/// with an Install button that opens the package manager on the package that
/// provides them. If the listing fails the sheet says so and offers nothing.
final class NewDesktopViewController: FormViewController {
    private let manager = SessionManager.shared
    private var preset: String?
    private var display: DisplayProfile? = .landscape
    private var sizePicker: SizePickerView?
    private var start: UIButton?
    private var foregroundObserver: NSObjectProtocol?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "New Desktop"
        navigationItem.rightBarButtonItem = closeButtonItem()
        manager.onPresetListChanged = { [weak self] in self?.rebuild() }
        manager.refreshPresetList()
        // Back from Sileo after an install: ask again.
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.manager.refreshPresetList() }
        rebuild()
    }

    deinit {
        if let foregroundObserver { NotificationCenter.default.removeObserver(foregroundObserver) }
    }

    /// Installed, or already running (a desktop whose package went away while it
    /// ran can still be opened).
    private func offered(_ e: PresetEntry) -> Bool {
        e.installed || manager.liveSession(preset: e.id) != nil
    }

    private func rebuild() {
        clearForm()
        let entries: [PresetEntry]
        switch manager.presetList {
        case .loading:
            section("Desktop")
            note("Asking xios-session which desktops are installed...")
            start = nil
            return
        case .broken(let why):
            section("Desktop")
            note("The desktop list is broken: \(why)", color: .systemRed)
            note("Nothing can be started from here until xios-session answers. "
                 + "Check that xios-session and xios-launcher-tools are installed and up to date.")
            buttonRow([pill("Try Again") { [weak self] in self?.manager.refreshPresetList() }])
            start = nil
            return
        case .loaded(let all):
            entries = DesktopCatalog.ordered(all.filter { $0.kind == .desktop })
        }
        let available = entries.filter(offered)
        let missing = entries.filter { !offered($0) }
        if preset == nil || !available.contains(where: { $0.id == preset }) { preset = available.first?.id }
        defer { listMissing(missing) }
        guard let chosenID = preset, let chosen = available.first(where: { $0.id == chosenID }) else {
            section("Desktop")
            note("No desktop is installed. Install one below.", color: .systemOrange)
            start = nil
            return
        }
        section("Desktop")
        for e in available {
            let p = DesktopCatalog.card(for: e)
            let live = manager.liveSession(preset: e.id)
            let starting = live == nil && manager.isStarting(preset: e.id)
            let memory = p.memory.map { "Memory: \($0)" } ?? "Memory: not measured yet"
            let detail = live != nil ? "Already running. Opening it instead of starting another."
                : (starting ? "Starting now..." : "\(p.detail). \(memory)")
            _ = row(title: p.title, detail: detail, symbol: p.symbol,
                    selected: e.id == chosenID) { [weak self] in
                self?.preset = e.id
                self?.rebuild()
            }
        }

        let existing = manager.liveSession(preset: chosenID)
        if existing == nil {
            section("Screen Size")
            let picker = SizePickerView(initial: display)
            picker.onChange = { [weak self] profile in
                self?.display = profile
                self?.start?.isEnabled = self?.sizePicker?.isValid ?? true
            }
            sizePicker = picker
            stack.addArrangedSubview(picker)
            note("Default lets the desktop pick its own size.")
        } else {
            sizePicker = nil
        }

        let title = DesktopCatalog.card(for: chosen).title
        let go = pill(existing != nil ? "Open \(title)" : "Start \(title)", selected: true) { [weak self] in
            self?.go()
        }
        start = go
        if existing == nil, manager.isStarting(preset: chosenID) { go.isEnabled = false }
        stack.setCustomSpacing(18, after: stack.arrangedSubviews.last ?? go)
        stack.addArrangedSubview(go)
    }

    /// The desktops that cannot start, each with an Install button for the
    /// package xios-session names.
    private func listMissing(_ missing: [PresetEntry]) {
        guard !missing.isEmpty else { return }
        if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(24, after: last) }
        section("Not Installed")
        for e in missing {
            let p = DesktopCatalog.card(for: e)
            let detail = e.install.isEmpty ? "Not installed" : "Needs the package \(e.install)"
            _ = row(title: p.title, detail: detail, symbol: p.symbol, enabled: false) {}
            if !e.install.isEmpty {
                let r = buttonRow([pill("Install \(e.install)") { [weak self] in self?.install(e.install) }])
                stack.setCustomSpacing(14, after: r)
            }
        }
    }

    /// Open the package manager on `package`: Sileo, else Zebra. The install
    /// itself happens there, with its own confirmation.
    private func install(_ package: String) {
        PackageManagerOpener.open(package) { [weak self] opened in
            guard let self else { return }
            if !opened {
                Toast.show("No package manager opened. Install \(package) from Sileo or Zebra.", in: self.view)
            }
        }
    }

    private func go() {
        guard let preset else { return }
        if let existing = manager.liveSession(preset: preset) {
            dismiss(animated: true) { [manager] in manager.present(existing) }
            return
        }
        guard sizePicker?.isValid ?? true else { return }
        let chosen = display
        dismiss(animated: true) { [manager] in
            manager.startDesktop(preset: preset, display: chosen)
        }
    }
}

/// Tries each package-manager URL for a package in turn (PackageManagerLink).
enum PackageManagerOpener {
    static func open(_ package: String, completion: @escaping (Bool) -> Void) {
        var urls = PackageManagerLink.urls(for: package)
        func next() {
            guard !urls.isEmpty else {
                NSLog("XIOS install %@: no package manager opened", package)
                completion(false)
                return
            }
            let url = urls.removeFirst()
            UIApplication.shared.open(url, options: [:]) { ok in
                NSLog("XIOS install %@: open %@ -> %d", package, url.absoluteString, ok ? 1 : 0)
                if ok { completion(true) } else { next() }
            }
        }
        next()
    }
}

/// Change a running desktop's size (restarts that desktop at the new size).
final class ChangeSizeViewController: FormViewController {
    private let connection: SessionConnection
    private var display: DisplayProfile?
    private var picker: SizePickerView?

    init(connection: SessionConnection) {
        self.connection = connection
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Change Size"
        navigationItem.rightBarButtonItem = closeButtonItem()
        display = connection.info.requestedProfile
        section(connection.info.title)
        let p = SizePickerView(initial: display)
        p.onChange = { [weak self] in self?.display = $0 }
        picker = p
        stack.addArrangedSubview(p)
        note("The desktop restarts at the new size. Open windows are lost.")
        stack.addArrangedSubview(pill("Restart at This Size", selected: true) { [weak self] in
            guard let self, self.picker?.isValid ?? true, let display = self.display else {
                self?.note("Pick a size first.", color: .systemOrange)
                return
            }
            let connection = self.connection
            self.dismiss(animated: true) { SessionManager.shared.resize(connection, to: display) }
        })
    }
}
