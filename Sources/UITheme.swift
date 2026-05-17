import Cocoa

enum UITheme {
    static let success = dynamicColor { appearance in
        appearance.isDarkMode ? NSColor(calibratedRed: 0.49, green: 0.74, blue: 0.57, alpha: 1) : NSColor(calibratedRed: 0.31, green: 0.54, blue: 0.4, alpha: 1)
    }

    static let successSoft = dynamicColor { appearance in
        appearance.isDarkMode ? NSColor(calibratedRed: 0.41, green: 0.62, blue: 0.5, alpha: 1) : NSColor(calibratedRed: 0.43, green: 0.65, blue: 0.5, alpha: 1)
    }

    static let warning = dynamicColor { appearance in
        appearance.isDarkMode ? NSColor(calibratedRed: 0.87, green: 0.68, blue: 0.41, alpha: 1) : NSColor(calibratedRed: 0.72, green: 0.47, blue: 0.18, alpha: 1)
    }

    static let backgroundBase = dynamicColor { appearance in
        appearance.isDarkMode ? NSColor(calibratedRed: 0.12, green: 0.15, blue: 0.13, alpha: 1) : NSColor(calibratedRed: 0.96, green: 0.94, blue: 0.9, alpha: 1)
    }

    static let panelFill = dynamicColor { appearance in
        appearance.isDarkMode ? NSColor(calibratedWhite: 0.18, alpha: 0.88) : NSColor(calibratedWhite: 1.0, alpha: 0.72)
    }

    static let panelFillStrong = dynamicColor { appearance in
        appearance.isDarkMode ? NSColor(calibratedWhite: 0.16, alpha: 0.94) : NSColor(calibratedWhite: 1.0, alpha: 0.88)
    }

    static let panelBorder = dynamicColor { appearance in
        appearance.isDarkMode ? NSColor(calibratedWhite: 1.0, alpha: 0.08) : NSColor(calibratedRed: 0.15, green: 0.25, blue: 0.2, alpha: 0.12)
    }

    static let panelBorderStrong = dynamicColor { appearance in
        appearance.isDarkMode ? NSColor(calibratedWhite: 1.0, alpha: 0.12) : NSColor(calibratedRed: 0.15, green: 0.25, blue: 0.2, alpha: 0.22)
    }

    static let accentLine = dynamicColor { appearance in
        appearance.isDarkMode ? UITheme.successSoft.withAlphaComponent(0.92) : UITheme.success.withAlphaComponent(0.9)
    }

    static let windowMaterial: NSVisualEffectView.Material = .hudWindow
    static let sidebarMaterial: NSVisualEffectView.Material = .underWindowBackground
    static let contentMaterial: NSVisualEffectView.Material = .popover

    private static func dynamicColor(_ provider: @escaping (NSAppearance) -> NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            provider(appearance)
        }
    }
}

private extension NSAppearance {
    var isDarkMode: Bool {
        bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}
