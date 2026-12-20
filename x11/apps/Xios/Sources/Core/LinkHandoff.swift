import Foundation

/// Web and mail links sent to a desktop: from the share extension and from other apps
/// as `xios://open?url=<percent-encoded link>`, and from the Shortcuts action.
/// Pure, so Tests/ can check it.
enum LinkHandoff {
    static let scheme = "xios"
    private static let schemes: Set<String> = ["http", "https", "mailto"]

    /// The link as ioscd's OPEN_URL takes it (its url_is_openable), or nil when a
    /// desktop should not open it. Any app can send an xios:// URL, so this decides
    /// what may reach a desktop; ioscd checks again.
    static func link(_ url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), schemes.contains(scheme) else { return nil }
        let text = url.absoluteString
        guard text.utf8.count <= 6000, text.utf8.count > scheme.utf8.count + 1,
              text.utf8.allSatisfy({ allowed.contains($0) }) else { return nil }
        if scheme != "mailto" {
            guard let host = url.host, !host.isEmpty else { return nil }
        }
        return text
    }

    /// The link iOS opened the app with: a web link itself, when the app is the iPad's
    /// default browser, or the one inside an `xios://open?url=` URL.
    static func link(fromAppURL url: URL) -> String? {
        if let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" { return link(url) }
        guard url.scheme?.lowercased() == scheme, url.host?.lowercased() == "open",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let value = items.first(where: { $0.name == "url" })?.value,
              let target = URL(string: value) else { return nil }
        return link(target)
    }

    /// The `xios://open?url=` URL that carries `link`.
    static func appURL(for link: String) -> URL? {
        var unreserved = CharacterSet.alphanumerics
        unreserved.insert(charactersIn: "-._~")
        guard let value = link.addingPercentEncoding(withAllowedCharacters: unreserved) else { return nil }
        return URL(string: "\(scheme)://open?url=\(value)")
    }

    private static let allowed = Set(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:/?#[]@!$&'()*+,;=%".utf8)
}
