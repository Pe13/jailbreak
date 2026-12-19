import Foundation

/// How often a desktop redraws while the app is in the background, saved as `fps=<n>` in the
/// file below (0: no limit). iosc owns the decision and re-reads the file while it runs
/// (iosc_saved_background_fps); xios-background-fps is the same setting on the command line.
enum BackgroundRate {
    static let standard = 2
    static let presets = [1, 2, 5, 10, 30, 60]
    static let range = 0...120

    static var path: String { XiosRuntimePaths.prefixed("/var/mobile/.config/xios/background-fps") }

    static func load() -> Int {
        (try? String(contentsOfFile: path, encoding: .utf8)).flatMap(parse) ?? standard
    }

    static func parse(_ text: String) -> Int? {
        for line in text.split(separator: "\n") where line.hasPrefix("fps=") {
            if let v = Int(line.dropFirst("fps=".count)), range.contains(v) { return v }
        }
        return nil
    }

    /// Returns an error message, or nil on success.
    static func save(_ fps: Int) -> String? {
        do {
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                                    withIntermediateDirectories: true)
            try "fps=\(fps)\n".write(toFile: path, atomically: true, encoding: .utf8)
            return nil
        } catch {
            return "Could not save the rate: \(error.localizedDescription)"
        }
    }
}
