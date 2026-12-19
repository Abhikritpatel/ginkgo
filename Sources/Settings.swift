import SwiftUI

struct RGB: Codable, Equatable {
    var r: Float, g: Float, b: Float
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    static func mix(_ a: RGB, _ b: RGB, _ t: Float) -> RGB {
        RGB(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t)
    }
    func scaled(_ k: Float) -> RGB { RGB(r * k, g * k, b * k) }
    var color: Color { Color(red: Double(r), green: Double(g), blue: Double(b)) }
}

enum Palette: String, Codable, CaseIterable, Identifiable {
    case ginkgo = "Ginkgo", maple = "Maple", sakura = "Sakura", evergreen = "Evergreen", moonlight = "Moonlight", custom = "Custom"
    var id: String { rawValue }
    /// Leaf colours from deepest shadow to brightest highlight.
    func ramp(custom c: RGB) -> [RGB] {
        switch self {
        case .ginkgo: return [RGB(0.34, 0.17, 0.05), RGB(0.66, 0.43, 0.15), RGB(0.82, 0.71, 0.30), RGB(0.90, 0.86, 0.58), RGB(0.96, 0.96, 0.93)]
        case .maple: return [RGB(0.28, 0.05, 0.04), RGB(0.62, 0.14, 0.07), RGB(0.88, 0.33, 0.12), RGB(0.98, 0.60, 0.30), RGB(1, 0.90, 0.78)]
        case .sakura: return [RGB(0.30, 0.10, 0.18), RGB(0.64, 0.28, 0.42), RGB(0.90, 0.52, 0.66), RGB(0.98, 0.76, 0.84), RGB(1, 0.95, 0.97)]
        case .evergreen: return [RGB(0.04, 0.18, 0.08), RGB(0.12, 0.40, 0.17), RGB(0.32, 0.66, 0.28), RGB(0.65, 0.87, 0.50), RGB(0.94, 1, 0.88)]
        case .moonlight: return [RGB(0.08, 0.12, 0.28), RGB(0.20, 0.32, 0.60), RGB(0.42, 0.60, 0.88), RGB(0.70, 0.84, 0.98), RGB(0.95, 0.98, 1)]
        case .custom:
            let w = RGB(1, 1, 1)
            return [c.scaled(0.3), c.scaled(0.65), c, RGB.mix(c, w, 0.45), RGB.mix(c, w, 0.9)]
        }
    }
}

enum CharSet: String, Codable, CaseIterable, Identifiable {
    case letters = "Letters", binary = "Binary", symbols = "Symbols", custom = "Custom"
    var id: String { rawValue }
    /// Ordered from light strokes to heavy ones.
    func glyphs(custom: String) -> [Character] {
        switch self {
        case .letters: return Array("ritfcvsuoaexyVXY08%#")
        case .binary: return Array("1100")
        case .symbols: return Array(":;+=*oO&%#@")
        case .custom:
            let c = custom.filter { !$0.isWhitespace }.prefix(60)
            return c.isEmpty ? Array("ritfcvsuoaexyVXY08%#") : Array(c)
        }
    }
}

struct TreeSettings: Codable, Equatable {
    var isOn = true
    var palette = Palette.ginkgo
    var customColor = RGB(0.35, 0.75, 0.85)
    var charSet = CharSet.letters
    var customChars = "hello"
    var size = 1.0
    var positionX = 0.0
    var cell = 10.0
    var fullness = 1.0
    var wind = 1.0
    var leafFall = 1.0
    var shimmer = 1.0
    var stars = 1.0
    var glow = 1.0
    var brightness = 1.0
    var backdrop = 1.0
    var fps = 30
    var allDisplays = true
    var hideIcons = false
    var seed: UInt32 = 1
}

final class Store: ObservableObject {
    static let key = "settings"
    @Published var s: TreeSettings {
        didSet {
            guard s != oldValue else { return }
            if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: Store.key) }
            onChange?(oldValue, s)
        }
    }
    var onChange: ((TreeSettings, TreeSettings) -> Void)?
    init() {
        if let d = UserDefaults.standard.data(forKey: Store.key), let v = try? JSONDecoder().decode(TreeSettings.self, from: d) { s = v }
        else { s = TreeSettings() }
    }
}
