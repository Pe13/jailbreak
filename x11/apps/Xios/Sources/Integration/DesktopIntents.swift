import AppIntents
import Foundation

// The app's Shortcuts actions. They run inside the app, not in an App Intents
// extension: ioscd lets only */Xios.app/Xios switch desktops (invariant 57).
//
// Shortcuts finds them through Metadata.appintents, which Xcode normally extracts from
// this file. Here make-intents-metadata.py writes it: change both together.

struct DesktopEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Desktop"
    static var defaultQuery = DesktopQuery()
    /// The preset's name (gnome, kde, niri, ...).
    let id: String
    let title: String
    var displayRepresentation: DisplayRepresentation { .init(title: "\(title)") }
}

struct DesktopQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [DesktopEntity] {
        try await installed().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [DesktopEntity] { try await installed() }

    private func installed() async throws -> [DesktopEntity] {
        let entries = try await withCheckedThrowingContinuation { c in
            IOSCDClient.shared.presets { c.resume(with: $0.mapError { DesktopIntentError($0.message) }) }
        }
        return DesktopCatalog.ordered(entries.filter { $0.kind == .desktop && $0.installed })
            .map { DesktopEntity(id: $0.id, title: DesktopCatalog.card(for: $0).title) }
    }
}

struct DesktopAppEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Desktop App"
    static var defaultQuery = DesktopAppQuery()
    /// The desktop-file id.
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { .init(title: "\(name)") }
}

struct DesktopAppQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [DesktopAppEntity] {
        try await apps().filter { identifiers.contains($0.id) }
            .map { DesktopAppEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [DesktopAppEntity] {
        try await apps().filter(\.enabled).map { DesktopAppEntity(id: $0.id, name: $0.name) }
    }

    func apps() async throws -> [LauncherApp] {
        let list = await withCheckedContinuation { c in
            IOSCDClient.shared.appsList { c.resume(returning: $0) }
        }
        if let error = list.error { throw DesktopIntentError(error) }
        return list.apps
    }
}

struct OpenDesktopIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Desktop"
    static var description = IntentDescription(
        "Shows a desktop and starts it if it isn't running. Without a choice, shows the desktop used last.")
    static var openAppWhenRun = true

    @Parameter(title: "Desktop") var desktop: DesktopEntity?

    @MainActor
    func perform() async throws -> some IntentResult {
        let manager = SessionManager.shared
        await manager.readDesktops()
        if let desktop {
            if let live = manager.liveSession(preset: desktop.id) {
                manager.present(live)
            } else {
                manager.startDesktop(preset: desktop.id, display: .landscape)
            }
        } else if let current = manager.currentDesktop {
            manager.present(current)
        } else {
            throw DesktopIntentError("No desktop is running.")
        }
        return .result()
    }
}

struct OpenDesktopAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Open App on Desktop"
    static var description = IntentDescription("Opens an app in the desktop used last.")
    static var openAppWhenRun = true

    @Parameter(title: "App") var app: DesktopAppEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        let manager = SessionManager.shared
        await manager.readDesktops()
        guard let target = manager.currentDesktop else {
            throw DesktopIntentError("No desktop is running.")
        }
        guard let chosen = try await DesktopAppQuery().apps().first(where: { $0.id == app.id }) else {
            throw DesktopIntentError("\(app.name) is not installed.")
        }
        manager.present(target)
        let why = await withCheckedContinuation { c in
            manager.openApp(chosen, in: target) { c.resume(returning: $0) }
        }
        if let why { throw DesktopIntentError(why) }
        return .result()
    }
}

struct OpenDesktopLinkIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Link on Desktop"
    static var description = IntentDescription(
        "Opens a web or mail link with the default app of the desktop used last.")
    static var openAppWhenRun = true

    @Parameter(title: "Link") var link: URL

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let text = LinkHandoff.link(link) else {
            throw DesktopIntentError("Only web and mail links can be opened on a desktop.")
        }
        let why = await withCheckedContinuation { c in
            SessionManager.shared.openLink(text) { c.resume(returning: $0) }
        }
        if let why { throw DesktopIntentError(why) }
        return .result()
    }
}

struct DesktopStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Desktop Status"
    static var description = IntentDescription("Returns the desktops and their state as text, one per line.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let manager = SessionManager.shared
        await manager.readDesktops()
        let lines = manager.sessions.map { c -> String in
            let size = c.info.size.map { ", \($0.width)x\($0.height)" } ?? ""
            return "\(c.info.title): \(c.info.state.title)\(size)"
        }
        return .result(value: lines.isEmpty ? "No desktop is running." : lines.joined(separator: "\n"))
    }
}

/// Only Shortcuts uses these types, by name at run time, so the optimiser would drop
/// them. AppDelegate calls this to keep them in the program.
enum DesktopIntents {
    @inline(never) @_optimize(none)
    static func keep() {
        let types: [any AppIntent.Type] = [OpenDesktopIntent.self, OpenDesktopAppIntent.self,
                                           OpenDesktopLinkIntent.self, DesktopStatusIntent.self]
        _ = types
    }
}

/// Shortcuts shows the message as it is.
struct DesktopIntentError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    init(_ message: String) { self.message = message }
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

extension SessionManager {
    /// Up to date even when the app was launched, or is still, in the background.
    @MainActor
    func readDesktops() async {
        await withCheckedContinuation { c in registry.readOnce { c.resume() } }
    }
}
