import Foundation

/// The KDE desktop's scale: how many screen pixels make one desktop point. Chosen in
/// Settings, saved as `scale=auto` or `scale=<number>` in the file below, and read by
/// run-kde-plasma.sh (kde_resolve_output_scale) when a KDE desktop starts. The
/// script owns the real decision; the numbers here only label the choices.
enum DesktopScale {
    static let presets: [Double] = [1.5, 2, 2.5, 3]
    static let range: ClosedRange<Double> = 1...4
    /// run-kde-plasma.sh keeps this many points free around a KDE desktop
    /// (XIOS_KDE_DESKTOP_INSET).
    static let desktopInset = 80

    /// The screen in pixels, set at launch like DisplayProfile's edges.
    static var screenLongPixels = 2880
    static var screenShortPixels = 2160
    static var screenPixelsPerPoint = 2.0

    static var path: String { XiosRuntimePaths.prefixed("/var/mobile/.config/xios/scale") }

    /// The saved choice: nil means Auto.
    static func load() -> Double? {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        return parse(text)
    }

    static func parse(_ text: String) -> Double? {
        for line in text.split(separator: "\n") where line.hasPrefix("scale=") {
            let value = line.dropFirst("scale=".count).trimmingCharacters(in: .whitespaces)
            guard let v = Double(value), range.contains(v) else { return nil }
            return v
        }
        return nil
    }

    /// Save a choice (nil for Auto). Returns an error message, or nil on success.
    static func save(_ value: Double?) -> String? {
        if let value, !range.contains(value) {
            return "Use a scale from \(format(range.lowerBound)) to \(format(range.upperBound))."
        }
        let text = "scale=\(value.map(format) ?? "auto")\n"
        do {
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                                    withIntermediateDirectories: true)
            try text.write(toFile: path, atomically: true, encoding: .utf8)
            return nil
        } catch {
            return "Could not save the scale: \(error.localizedDescription)"
        }
    }

    /// What Auto picks: about 820 points on the short edge, in steps of 0.25. Same
    /// rule as kde_resolve_output_scale.
    static func auto(shortEdgePixels: Int = screenShortPixels) -> Double {
        let raw = Double(shortEdgePixels) / 820
        return min(max((raw * 4).rounded() / 4, range.lowerBound), range.upperBound)
    }

    /// The desktop's size in points at a scale, as the session will lay it out.
    static func desktopSize(scale: Double) -> (width: Int, height: Int) {
        let longPoints = Double(screenLongPixels) / screenPixelsPerPoint - Double(desktopInset)
        let shortPoints = Double(screenShortPixels) / screenPixelsPerPoint - Double(desktopInset)
        let factor = screenPixelsPerPoint / scale
        return (Int(longPoints * factor), Int(shortPoints * factor))
    }

    static func format(_ value: Double) -> String {
        var s = String(format: "%.2f", value)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
}
