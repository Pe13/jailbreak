import Foundation

/// The desktop presets the launcher offers, as xios-session lists them.
///
/// The authority is `xios-session presets --all` (its `xs_preset_list`): every
/// preset it knows, whether it can start (xs_preset_check, the same test a start
/// hits first), its title, the package that installs it, and where it is offered.
/// The app runs as `mobile` and cannot run xios-session, so it asks ioscd, whose
/// `PRESETS\tall` verb runs that command as root (xios-launcher-tools 0.1.15-12).
///
/// There is no fallback list (owner, 2026-12-09): when the listing cannot be had
/// or read, the launcher says the list is broken and why, and offers nothing.
/// An ioscd or xios-session too old to give the full listing answers with bare
/// preset names; that is reported as broken too, naming the versions needed.
struct PresetEntry: Equatable {
    enum Kind: String {
        /// Offered on the New Desktop sheet.
        case desktop
        /// Offered under Settings > Developer.
        case extra
        /// Another name for a preset listed on its own (kde-desktop): not shown.
        case alias
    }

    let id: String
    let installed: Bool
    let title: String
    /// The package that provides the preset (a meta package such as xios-niri).
    let install: String
    let kind: Kind
}

enum PresetList: Equatable {
    /// No answer yet.
    case loading
    case loaded([PresetEntry])
    /// The listing failed; the text says why, for the user.
    case broken(String)

    var entries: [PresetEntry] {
        if case .loaded(let e) = self { return e }
        return []
    }

    func entry(_ id: String) -> PresetEntry? { entries.first { $0.id == id } }

    func isInstalled(_ id: String) -> Bool { entry(id)?.installed ?? false }
}

enum PresetListing {
    static let requestLine = "PRESETS\tall\n"
    static let needs = "xios-session 1.0.86-43 and xios-launcher-tools 0.1.15-12 or newer"

    /// A preset name as ioscd relays it: [a-z0-9-], 1...31 characters.
    static func validID(_ s: Substring) -> Bool {
        !s.isEmpty && s.count <= 31 && s.allSatisfy {
            ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9") || $0 == "-"
        }
    }

    /// ioscd's reply to PRESETS\tall: listing lines, then PRESETS_END\t<status>,
    /// or ERR <msg>. Lines are
    ///   <id>\t<installed|missing>\t<title>\t<install package>\t<desktop|extra|alias>
    /// An unknown kind is offered as a desktop (a newer xios-session knows more).
    static func parse(_ lines: [String]) -> Result<[PresetEntry], PresetListingError> {
        var entries: [PresetEntry] = []
        var bareNames = 0
        for line in lines {
            if line.hasPrefix("ERR") {
                return .failure(.init("ioscd refused the request: \(line.dropFirst(3).trimmingCharacters(in: .whitespaces))"))
            }
            if line.hasPrefix("PRESETS_END") {
                let status = line.split(separator: "\t").dropFirst().first.map(String.init) ?? "?"
                guard status == "0" else {
                    return .failure(.init("xios-session presets --all failed (exit status \(status))"))
                }
                if entries.isEmpty {
                    return .failure(.init(bareNames > 0
                        ? "the installed ioscd or xios-session is too old to list desktops; needs \(needs)"
                        : "xios-session listed no desktops"))
                }
                return .success(entries)
            }
            let f = line.split(separator: "\t", omittingEmptySubsequences: false)
            if f.count == 1, validID(f[0]) { bareNames += 1; continue }
            guard f.count == 5, validID(f[0]), f[1] == "installed" || f[1] == "missing" else {
                return .failure(.init("unreadable line in the desktop list: \(line)"))
            }
            entries.append(PresetEntry(id: String(f[0]), installed: f[1] == "installed",
                                       title: f[2].isEmpty ? String(f[0]) : String(f[2]),
                                       install: String(f[3]),
                                       kind: PresetEntry.Kind(rawValue: String(f[4])) ?? .desktop))
        }
        return .failure(.init("the desktop list ended early (no PRESETS_END from ioscd)"))
    }
}

struct PresetListingError: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}

/// Opening a package manager on a package: Sileo first, then Zebra. Both are
/// URL schemes the apps register (Sileo 2.5 `sileo://package/<id>`, Zebra 1.1
/// `zbra://packages/<id>`); no privileged code in the app.
enum PackageManagerLink {
    static func urls(for package: String) -> [URL] {
        // Debian package names: lowercase letters, digits, + - .
        guard !package.isEmpty, package.allSatisfy({
            ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9") || "+-.".contains($0) })
        else { return [] }
        return ["sileo://package/\(package)", "zbra://packages/\(package)"].compactMap(URL.init(string:))
    }
}
