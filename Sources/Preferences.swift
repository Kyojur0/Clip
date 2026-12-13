import AppKit

enum ClipTheme: Int, Codable, CaseIterable {
    case dark, light, system
    var name: String { ["Dark", "Light", "System"][rawValue] }
    var appearance: NSAppearance? {
        switch self {
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        case .system: return nil
        }
    }
}

enum ClipAccent: String, Codable, CaseIterable {
    case blue, violet, pink, coral, orange, mint, teal, graphite

    var base: NSColor {
        let hex: Int
        switch self {
        case .blue: hex = 0x489bff
        case .violet: hex = 0x9375ff
        case .pink: hex = 0xef65b2
        case .coral: hex = 0xfa695f
        case .orange: hex = 0xf3983c
        case .mint: hex = 0x4fc187
        case .teal: hex = 0x34b6cf
        case .graphite: hex = 0x90939e
        }
        return NSColor(clipRGB: hex)
    }

    func tint(dark: Bool) -> NSColor {
        base.blended(withFraction: dark ? 0.36 : 0.4, of: dark ? .white : .black) ?? base
    }
}

extension NSColor {
    convenience init(clipRGB hex: Int, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

enum NumberMode: Int, Codable, CaseIterable {
    case always, holding, off
    var name: String { ["Always", "While holding ⌘", "Off"][rawValue] }
    func visible(command: Bool) -> Bool { self == .always || (self == .holding && command) }
}

enum Spring: Int, Codable, CaseIterable {
    case soft, natural, lively
    var name: String { ["Soft", "Natural", "Lively"][rawValue] }
    var peak: CGFloat { [1, 1.006, 1.032][rawValue] }
}

struct CapturePolicy: Codable, Equatable {
    var text = true
    var links = true
    var images = true
    var enabled: Bool { text || links || images }
    func includes(_ entry: Entry) -> Bool {
        if entry.thumbnail != nil { return images }
        return entry.isLink ? links : text
    }
}

/// Only preferences are encoded. Clipboard entries, search queries and preview
/// data have no persistence path.
struct ClipPreferences: Codable, Equatable {
    static let limits = [25, 50, 100, 200, 500]
    var theme = ClipTheme.dark
    var accent = ClipAccent.blue
    var comfortable = false
    var fontSize = 16
    var opacity = 96
    var showHints = true
    var shortcut = Shortcut.standard
    var mouseOnly = false
    var directPaste = true
    var preferPlain = false
    var numbers = NumberMode.always
    var animations = true
    var milliseconds = Motion.standard
    var spring = Spring.natural
    var hover = true
    var hoverDelay = 250
    var capture = CapturePolicy()
    var limit = 100

    var motion: Motion {
        Motion(milliseconds: animations ? milliseconds : 0,
               reduce: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, spring: spring)
    }

    private static let storageKey = "clipSettings.v1"
    static func load(from defaults: UserDefaults = .standard) -> Self {
        if let data = defaults.data(forKey: storageKey),
           var value = try? PropertyListDecoder().decode(Self.self, from: data) {
            value.fontSize = min(20, max(13, value.fontSize))
            value.opacity = min(100, max(65, value.opacity))
            value.hoverDelay = min(1000, max(100, value.hoverDelay))
            value.milliseconds = min(320, max(1, value.milliseconds))
            if !limits.contains(value.limit) { value.limit = 100 }
            return value
        }
        // Migrate the pre-1.3 settings, including an explicitly chosen Instant.
        var value = Self()
        value.theme = ClipTheme(rawValue: defaults.integer(forKey: "style")) ?? .dark
        value.comfortable = defaults.bool(forKey: "comfortableRows")
        value.showHints = !defaults.bool(forKey: "hideHints")
        value.mouseOnly = defaults.bool(forKey: "mouseOnly")
        value.shortcut = Shortcut.load(from: defaults)
        if let duration = defaults.object(forKey: "duration") as? Int {
            value.animations = duration > 0
            if value.animations { value.milliseconds = min(320, duration) }
        }
        return value
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? PropertyListEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}
