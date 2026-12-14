import AppKit
import SwiftUI

enum Theme {
    /// Warm halo gold; deeper in light mode so links and the caret stay legible.
    static let accent = adaptive(dark: NSColor(red: 0.98, green: 0.80, blue: 0.45, alpha: 1),
                                 light: NSColor(red: 0.78, green: 0.53, blue: 0.08, alpha: 1))
    /// AppKit form of `accent` (text caret).
    static let accentNSColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.98, green: 0.80, blue: 0.45, alpha: 1)
            : NSColor(red: 0.78, green: 0.53, blue: 0.08, alpha: 1)
    }
    /// AppKit form of `surfaceStrong` (inline code background).
    static let surfaceStrongNSColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.09) : NSColor(white: 0, alpha: 0.07)
    }
    static let surface = adaptive(dark: NSColor(white: 1, alpha: 0.06), light: NSColor(white: 0, alpha: 0.045))
    static let surfaceStrong = adaptive(dark: NSColor(white: 1, alpha: 0.09), light: NSColor(white: 0, alpha: 0.07))
    static let hairline = adaptive(dark: NSColor(white: 1, alpha: 0.08), light: NSColor(white: 0, alpha: 0.09))
    static let codeBackground = adaptive(dark: NSColor(white: 0, alpha: 0.28), light: NSColor(white: 0, alpha: 0.04))

    /// Corner radius of the window (matches the material's mask).
    static let windowRadius: CGFloat = 16

    /// Solid fill behind the whole window; nil lets the translucent material show.
    static func windowFill(_ theme: AppTheme) -> Color? {
        switch theme {
        case .translucent: return nil
        case .light: return .white
        case .dark: return Color(red: 0.125, green: 0.102, blue: 0.086) // deep espresso brown
        }
    }

    /// Background of full-window sheets (Settings, Chats).
    static func sheetFill(_ theme: AppTheme) -> Color {
        switch theme {
        case .translucent: return Color(white: 0.11).opacity(0.97)
        case .light: return .white
        case .dark: return Color(red: 0.145, green: 0.118, blue: 0.10)
        }
    }

    /// A colour that follows the window's effective appearance.
    static func adaptive(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }
}

/// Window appearance chosen in Settings.
enum AppTheme: String, CaseIterable, Identifiable {
    case translucent, light, dark = "solidDark"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .translucent: return "Translucent"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    var appearance: NSAppearance? { NSAppearance(named: self == .light ? .aqua : .darkAqua) }
}

private struct HaloThemeKey: EnvironmentKey {
    static let defaultValue: AppTheme = .translucent
}

extension EnvironmentValues {
    var haloTheme: AppTheme {
        get { self[HaloThemeKey.self] }
        set { self[HaloThemeKey.self] = newValue }
    }
}

/// The Halo mark: a single luminous ring.
struct HaloMark: View {
    var size: CGFloat = 16

    var body: some View {
        Circle()
            .strokeBorder(Theme.accent, lineWidth: max(1.5, size * 0.14))
            .frame(width: size, height: size)
            .shadow(color: Theme.accent.opacity(0.45), radius: size * 0.25)
    }

    /// Template image for the menu bar.
    @MainActor
    static func menuBarImage() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let inset = rect.insetBy(dx: 3.5, dy: 3.5)
            let path = NSBezierPath(ovalIn: inset)
            path.lineWidth = 2
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}

struct IconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering ? .primary : .secondary)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 7).fill(hovering ? Theme.surfaceStrong : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}
