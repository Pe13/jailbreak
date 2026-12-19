import Foundation
import GameController
import UIKit

/// Process-wide physical-keyboard bridge shared by the fullscreen Xios desktop and
/// native per-window host. GameController exposes raw HID transitions without
/// requiring a text field or first responder, which is exactly what a desktop
/// needs for held keys, simultaneous chords, and modifier-only shortcuts.
final class XiosHardwareKeyboard {
    typealias Handler = (_ keysym: UInt32, _ down: Bool, _ modifiers: UInt32) -> Void

    // Wire modifier bits (decoded by iosc.c keyboard_masks_from_app).
    static let shift: UInt32 = 1 << 0
    static let control: UInt32 = 1 << 1
    static let alternate: UInt32 = 1 << 2
    static let superKey: UInt32 = 1 << 3
    static let capsLock: UInt32 = 1 << 4
    static let numLock: UInt32 = 1 << 5

    private var handler: Handler?
    private var observers: [NSObjectProtocol] = []
    private var pressed: [Int: UInt32] = [:]
    private var modifiers: UInt32 = 0
    private var lastPhysicalTransition = Date.distantPast
    /// SpringBoard took the held Super for a system chord (Cmd+Tab): its release is
    /// not a tap.
    private var superTakenBySystem = false

    var isConnected: Bool { GCKeyboard.coalesced != nil }
    /// A physical keyboard came or went, for UI that depends on one being there.
    var onConnectionChanged: (() -> Void)?

    func start(_ handler: @escaping Handler) {
        guard self.handler == nil else { return }
        self.handler = handler
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: .GCKeyboardDidConnect, object: nil, queue: .main
        ) { [weak self] _ in
            self?.attach()
            self?.onConnectionChanged?()
        })
        observers.append(center.addObserver(
            forName: .GCKeyboardDidDisconnect, object: nil, queue: .main
        ) { [weak self] _ in
            self?.releaseAll()
            self?.onConnectionChanged?()
        })
        observers.append(center.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.releaseAll()
        })
        attach()
        observeForwardedChords()
    }

    // MARK: Cmd chords from the XiosCmdQ tweak

    /// SpringBoard owns Cmd+Q and Cmd+H as system key commands and never delivers the key
    /// to apps. The optional XiosCmdQ tweak (tweaks/XiosCmdQ) posts these Darwin
    /// notifications instead while Xios is displayed.
    private static let forwardedChords: [(notification: String, hid: Int)] = [
        ("com.max.xios.cmd-q", 0x14),   // Q
        ("com.max.xios.cmd-h", 0x0b),   // H
        // Cmd+Tab and Cmd+Space when Settings > Xios sends them to the desktop.
        ("com.max.xios.cmd-tab", 0x2b),     // Tab
        ("com.max.xios.cmd-space", 0x2c),   // Space
    ]

    private func observeForwardedChords() {
        for chord in Self.forwardedChords {
            CFNotificationCenterAddObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                Unmanaged.passUnretained(self).toOpaque(),
                { _, observer, name, _, _ in
                    guard let observer, let name else { return }
                    let keyboard = Unmanaged<XiosHardwareKeyboard>.fromOpaque(observer).takeUnretainedValue()
                    let notification = name.rawValue as String
                    guard let chord = XiosHardwareKeyboard.forwardedChords.first(where: { $0.notification == notification })
                    else { return }
                    DispatchQueue.main.async { keyboard.forwardCommandChord(hid: chord.hid) }
                },
                chord.notification as CFString, nil, .deliverImmediately)
        }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let keyboard = Unmanaged<XiosHardwareKeyboard>.fromOpaque(observer).takeUnretainedValue()
                DispatchQueue.main.async { keyboard.systemTookSuper() }
            },
            Self.commandTakenNotification as CFString, nil, .deliverImmediately)
    }

    /// Posted by XiosCmdQ when iPadOS takes a Cmd chord over Xios (Cmd+Tab, Cmd+Space
    /// left to the system): backboardd keeps the second key, so the desktop would see
    /// Cmd go down and up alone.
    static let commandTakenNotification = "com.max.xios.cmd-taken"

    private func systemTookSuper() {
        if modifiers & Self.superKey != 0 { superTakenBySystem = true }
    }

    /// Send the key to the desktop while Cmd is held, as if iPadOS had delivered it.
    /// Ignored if Cmd is no longer down: a late notification must not type a bare key.
    private func forwardCommandChord(hid: Int) {
        guard pressed[0xe3] != nil || pressed[0xe7] != nil else { return }
        transition(hid: hid, down: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.transition(hid: hid, down: false)
        }
    }

    func stop() {
        CFNotificationCenterRemoveEveryObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque())
        releaseAll()
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        handler = nil
    }

    func releasePressedKeys() {
        releaseAll()
    }

    /// UIKit can also call UIKeyInput for the same physical printable key while
    /// the desktop view owns the responder. Suppress only the immediate echo;
    /// on-screen keyboard input remains untouched even with a keyboard attached.
    func isLikelyUIKitEcho() -> Bool {
        GCKeyboard.coalesced != nil &&
            Date().timeIntervalSince(lastPhysicalTransition) < 0.12
    }

    private func attach() {
        guard let input = GCKeyboard.coalesced?.keyboardInput else { return }
        input.keyChangedHandler = { [weak self] _, _, code, down in
            let hid = code.rawValue
            if Thread.isMainThread {
                self?.transition(hid: hid, down: down)
            } else {
                DispatchQueue.main.async { [weak self] in
                    self?.transition(hid: hid, down: down)
                }
            }
        }
    }

    private func transition(hid: Int, down: Bool) {
        guard let keysym = Self.keysym(forHID: hid) else { return }
        let isSuper = Self.depressedModifierBit(forHID: hid) == Self.superKey
        if down {
            guard pressed[hid] == nil else { return }
            if isSuper && modifiers & Self.superKey == 0 { superTakenBySystem = false }
            if hid == 0x39 { modifiers ^= Self.capsLock }
            if hid == 0x53 { modifiers ^= Self.numLock }
            if let bit = Self.depressedModifierBit(forHID: hid) { modifiers |= bit }
            pressed[hid] = keysym
        } else {
            guard pressed.removeValue(forKey: hid) != nil else { return }
            if let bit = Self.depressedModifierBit(forHID: hid) { modifiers &= ~bit }
            if isSuper {
                // Cmd+Tab: iPadOS keeps the Tab and delivers the Cmd release to us
                // while its switcher is up; the app resigns only later (over 250 ms,
                // measured 2026-12-05). Cmd+Space is the same. Sent bare, the release
                // would be a lone Meta tap and open the desktop's launcher. XiosCmdQ
                // warns us at the Tab or Space (systemTookSuper), so mask it. A real Meta tap goes out at once:
                // holding it back delays the launcher and loses the first key typed.
                if superTakenBySystem && modifiers & Self.superKey == 0 {
                    superTakenBySystem = false
                    handler?(Self.maskKeysym, true, modifiers | Self.superKey)
                    handler?(Self.maskKeysym, false, modifiers | Self.superKey)
                }
            }
        }
        lastPhysicalTransition = Date()
        handler?(keysym, down, modifiers)
    }

    /// F24: bound to nothing in KDE or GNOME. The US keymap gives its key no symbol,
    /// so it needs iosc 0.9.54-25, which sends it as evdev KEY_F24 anyway.
    private static let maskKeysym: UInt32 = 0xffd5

    private func releaseAll() {
        // A Super press followed by its release with no key in between is a tap, which
        // opens the launcher (KWin's modifier-only shortcut, GNOME's overlay key). Here
        // the release only means the app lost the keyboard: iPadOS keeps the Tab of
        // Cmd+Tab, so the desktop saw Cmd go down and nothing else. Tap an unbound key
        // while Super is still down so the release can't count as a tap, as Windows
        // does with its menu mask key.
        if modifiers & Self.superKey != 0, handler != nil {
            handler?(Self.maskKeysym, true, modifiers)
            handler?(Self.maskKeysym, false, modifiers)
        }
        // Release ordinary keys while their chord modifiers are still active,
        // then release modifiers. This avoids a lost focus/background edge
        // leaving Ctrl, Alt, or a mouse-look movement key stuck on the desktop.
        let hids = pressed.keys.sorted {
            (Self.depressedModifierBit(forHID: $0) == nil ? 0 : 1,
             $0) <
            (Self.depressedModifierBit(forHID: $1) == nil ? 0 : 1,
             $1)
        }
        for hid in hids { transition(hid: hid, down: false) }
    }

    private static func depressedModifierBit(forHID hid: Int) -> UInt32? {
        switch hid {
        case 0xe1, 0xe5: return shift
        case 0xe0, 0xe4: return control
        case 0xe2, 0xe6: return alternate
        case 0xe3, 0xe7: return superKey
        default: return nil
        }
    }

    /// USB HID usage -> X keysym. The compositor advertises a pc105/us XKB
    /// keymap, so unshifted keysyms plus the independent modifier snapshot give
    /// clients the same semantics as an evdev keyboard.
    static func keysym(forHID hid: Int) -> UInt32? {
        XiosHardwareKeymap.keysym(forHID: hid)
    }
}
