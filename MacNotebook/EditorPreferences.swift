import AppKit
import SwiftUI

enum EditorAppearance: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: Self { self }

    var appKitAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

@MainActor
final class EditorPreferences: ObservableObject {
    struct Face: Identifiable {
        let id: String
        let name: String
    }

    private let defaults = UserDefaults.standard
    var onChange: (() -> Void)?
    @Published var appearance: EditorAppearance { didSet { persist() } }
    @Published var fontFamily: String { didSet { persist() } }
    @Published var fontName: String { didSet { persist() } }
    @Published var fontSize: Double { didSet { persist() } }
    @Published var wrap: Bool { didSet { persist() } }

    init() {
        let defaults = UserDefaults.standard
        appearance = EditorAppearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        fontFamily = defaults.string(forKey: "fontFamily") ?? "Menlo"
        fontName = defaults.string(forKey: "fontName") ?? "Menlo-Regular"
        let savedSize = defaults.double(forKey: "fontSize")
        fontSize = (8...72).contains(savedSize) ? savedSize : 13
        wrap = defaults.object(forKey: "wordWrap") as? Bool ?? true
    }

    var families: [String] { NSFontManager.shared.availableFontFamilies.sorted() }

    var faces: [Face] {
        (NSFontManager.shared.availableMembers(ofFontFamily: fontFamily) ?? []).compactMap { member in
            guard member.count >= 2, let id = member[0] as? String, let name = member[1] as? String else {
                return nil
            }
            return Face(id: id, name: name)
        }
    }

    var font: NSFont {
        NSFont(name: fontName, size: fontSize) ?? .monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }

    func selectFamily(_ family: String) {
        fontFamily = family
        fontName = faces.first(where: { $0.name == "Regular" })?.id ?? faces.first?.id ?? family
    }

    private func persist() {
        defaults.set(appearance.rawValue, forKey: "appearance")
        defaults.set(fontFamily, forKey: "fontFamily")
        defaults.set(fontName, forKey: "fontName")
        defaults.set(fontSize, forKey: "fontSize")
        defaults.set(wrap, forKey: "wordWrap")
        onChange?()
    }
}
