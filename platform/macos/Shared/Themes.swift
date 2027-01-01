import AppKit
import Observation
import PeakmonBridge
import UniformTypeIdentifiers

enum OverlayMaterial: String, CaseIterable { case glass, frost, solid }

private struct InvalidTheme: Error { let field: String }

struct ThemePack: Codable, Identifiable, Equatable {
    struct Palette: Codable, Equatable {
        let canvas: String
        let ink: String
        let secondary: String
        let divider: String
        let accent: String
    }
    struct Decoration: Codable, Equatable, Sendable {
        enum Form: String, Codable, Sendable { case square, pixel, cut, print }
        let form: Form
        let mark: [UInt16]

    }
    var decoration: Decoration? = nil
    let schema: Int
    let id: String
    let name: String
    let revision: UInt32
    let light: Palette
    let dark: Palette

    static func read(_ data: Data) throws -> ThemePack {
        let code = ThemeSchema.validate(data)
        guard code == 0 else {
            let errors = [
                "", "16 KiB", "schema / revision / JSON", "id", "name", "light · #RRGGBB", "light · 4.5∶1",
                "dark · #RRGGBB", "dark · 4.5∶1",
            ]
            throw InvalidTheme(field: errors[Int(code)])
        }
        return try JSONDecoder().decode(Self.self, from: data)
    }
}

@MainActor @Observable
final class ThemeRegistry {
    private struct Index: Codable {
        var selected: String?
        var packs: [ThemePack] = []
    }
    // Keep the existing 2.0 history and themes separate from the 1.x installation.
    static let directory = URL.applicationSupportDirectory.appending(
        path: "Peakmon 2", directoryHint: .isDirectory)
    private let directory: URL
    private let recovery: URL
    private let index: URL
    private var current = Index()
    private var accepted = Index()
    private var generation = 0
    var selectedID: String { active?.id ?? "peakmon.default" }
    var selectedName: String { active?.name ?? "Default" }
    var preview: ThemePack?
    var error: Error?
    func message(in language: AppLanguage) -> String? {
        if let invalid = error as? InvalidTheme {
            return language.localized("Invalid theme") + " · " + invalid.field
        }
        return error?.localizedDescription
    }
    var packs: [ThemePack] { current.packs }
    var active: ThemePack? { packs.first { $0.id == current.selected } }
    var material =
        OverlayMaterial(rawValue: UserDefaults.standard.string(forKey: "overlayMaterial") ?? "") ?? .glass
    {
        didSet { UserDefaults.standard.set(material.rawValue, forKey: "overlayMaterial") }
    }
    init(directory: URL = ThemeRegistry.directory) {
        self.directory = directory
        index = directory.appending(path: "themes.json")
        recovery = directory.appending(path: "pending.json")

        let pending = FileManager.default.fileExists(atPath: recovery.path)
        do {
            let source = pending ? recovery : index
            guard FileManager.default.fileExists(atPath: source.path) else { return }
            let bytes = try Data(contentsOf: source)
            guard bytes.count <= 1_048_576 else { throw CocoaError(.fileReadTooLarge) }
            let saved = try JSONDecoder().decode(Index.self, from: bytes)
            for pack in saved.packs {
                _ = try ThemePack.read(JSONEncoder().encode(pack))
            }
            if pending {
                try bytes.write(to: index, options: .atomic)
                try FileManager.default.removeItem(at: recovery)
            }
            current = saved
            accepted = saved
            if CommandLine.arguments.contains("--safe-theme") { current.selected = nil }
        } catch { self.error = error }
    }

    func choose() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.json]
        picker.allowsMultipleSelection = false
        guard picker.runModal() == .OK, let url = picker.url else { return }
        load(url)
    }

    func load(_ url: URL) {
        preview = nil
        do {
            guard url.lastPathComponent.hasSuffix(".peaktheme.json"),
                try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            else { throw CocoaError(.fileReadUnsupportedScheme) }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            preview = try ThemePack.read(file.read(upToCount: ThemeSchema.limit + 1) ?? Data())
            error = nil
        } catch { self.error = error }
    }

    func apply(_ pack: ThemePack?) {
        var next = current
        if let pack {
            next.packs.removeAll { $0.id == pack.id }
            next.packs.append(pack)
        }
        next.selected = pack?.id
        commit(next)
    }

    func remove(_ id: String) {
        var next = current
        if next.selected == id { next.selected = nil }
        next.packs.removeAll { $0.id == id }
        commit(next)
    }

    private func commit(_ next: Index) {
        do {
            let data = try JSONEncoder().encode(next)
            guard data.count <= 1_048_576 else { throw CocoaError(.fileWriteOutOfSpace) }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(accepted).write(to: recovery, options: .atomic)
            try data.write(to: index, options: .atomic)
            current = next
            generation += 1
            let request = generation
            error = nil
            preview = nil
            // Allow the UI to present before acknowledging the new palette.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard let self, self.generation == request else { return }
                do {
                    try FileManager.default.removeItem(at: self.recovery)
                    self.accepted = next
                } catch { self.error = error }
            }
        } catch { self.error = error }
    }
}
