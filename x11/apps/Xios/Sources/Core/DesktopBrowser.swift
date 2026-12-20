import Foundation

/// The browser links open in on a desktop. It is the freedesktop default, kept in
/// ~/.config/mimeapps.list, so `gio open` and every desktop's own apps follow it too.
struct DesktopBrowser: Equatable {
    /// The desktop-file name, "firefox.desktop".
    let id: String
    let name: String

    private static let handler = "x-scheme-handler/https"
    /// What xdg-settings sets for a default browser.
    private static let types = ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"]

    static var listPath: String { XiosRuntimePaths.prefixed("/var/mobile/.config/mimeapps.list") }
    /// Where desktop entries live, the first one winning.
    static var folders: [String] {
        ["/var/mobile/.local/share/applications", "/usr/local/share/applications",
         "/usr/share/applications"].map(XiosRuntimePaths.prefixed)
    }

    /// The installed browsers and the id of the default one. The default is nil when none
    /// is set or the one set is gone: the desktop then picks one itself.
    static func load(folders: [String] = folders, listPath: String = listPath)
        -> (browsers: [DesktopBrowser], current: String?) {
        var entries: [String: [String: String]] = [:]
        for folder in folders {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
            where file.hasSuffix(".desktop") && entries[file] == nil {
                guard let text = try? String(contentsOfFile: folder + "/" + file, encoding: .utf8) else { continue }
                entries[file] = group("Desktop Entry", in: text)
            }
        }
        let browsers = entries.compactMap { file, keys -> DesktopBrowser? in
            guard keys["NoDisplay"] != "true", keys["Hidden"] != "true", keys["Type"] == "Application",
                  (keys["MimeType"] ?? "").split(separator: ";").contains(where: { $0 == handler })
            else { return nil }
            return DesktopBrowser(id: file, name: keys["Name"] ?? file)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        let list = (try? String(contentsOfFile: listPath, encoding: .utf8)) ?? ""
        let wanted = (group("Default Applications", in: list)[handler] ?? "")
            .split(separator: ";").map(String.init).first { entries[$0] != nil }
        guard let wanted else { return (browsers, nil) }
        if browsers.contains(where: { $0.id == wanted }) { return (browsers, wanted) }
        // Firefox makes a hidden entry of its own when it sets itself as the default.
        let program = entries[wanted].flatMap(program(of:))
        return (browsers, browsers.first { program != nil && entries[$0.id].flatMap(program(of:)) == program }?.id)
    }

    /// Returns an error message, or nil on success.
    static func setDefault(_ id: String, listPath: String = listPath) -> String? {
        do {
            var text = ""
            // A list that is there but can't be read must not be replaced by an empty one.
            if FileManager.default.fileExists(atPath: listPath) {
                text = try String(contentsOfFile: listPath, encoding: .utf8)
            } else {
                try FileManager.default.createDirectory(atPath: (listPath as NSString).deletingLastPathComponent,
                                                        withIntermediateDirectories: true)
            }
            try settingDefault(id, in: text).write(toFile: listPath, atomically: true, encoding: .utf8)
            return nil
        } catch {
            return "Could not save the browser: \(error.localizedDescription)"
        }
    }

    /// `text` (a mimeapps.list) with `id` as the default browser and the rest unchanged.
    static func settingDefault(_ id: String, in text: String) -> String {
        let header = "[Default Applications]"
        var out: [String] = []
        var inDefaults = false, done = false
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") {
                inDefaults = trimmed == header
                out.append(line)
                if inDefaults && !done {
                    out += types.map { "\($0)=\(id)" }
                    done = true
                }
                continue
            }
            let key = trimmed.prefix { $0 != "=" }.trimmingCharacters(in: .whitespaces)
            if inDefaults && types.contains(key) { continue }
            out.append(line)
        }
        if !done { out = [header] + types.map { "\($0)=\(id)" } + (text.isEmpty ? [""] : [""] + out) }
        return out.joined(separator: "\n")
    }

    /// The keys of one group of a desktop entry or mimeapps.list.
    private static func group(_ name: String, in text: String) -> [String: String] {
        var keys: [String: String] = [:]
        var inside = false
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inside = line == "[\(name)]"; continue }
            guard inside, !line.hasPrefix("#"), let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            if keys[key] == nil { keys[key] = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces) }
        }
        return keys
    }

    /// The name of the program an entry runs.
    private static func program(of keys: [String: String]) -> String? {
        keys["Exec"]?.split(separator: " ").first
            .map { (String($0).trimmingCharacters(in: ["\""]) as NSString).lastPathComponent }
    }
}
