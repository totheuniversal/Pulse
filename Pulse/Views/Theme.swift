import SwiftUI

/// One hue per subsystem. Panels are also told apart by title and symbol, and no chart mixes two hues,
/// so color never carries meaning on its own.
enum Theme {
    static let cpu = Color(light: 0x257DE0, dark: 0x338CED)
    static let gpu = Color(light: 0xF47230, dark: 0xE76624)
    static let memory = Color(light: 0xEE7FAC, dark: 0xE24D8B)
    static let disk = Color(light: 0xF2A600, dark: 0xD28E05)
    static let network = Color(light: 0x00B894, dark: 0x00A888)

    static let panelRadius: CGFloat = 26
    static let panelSpacing: CGFloat = 14
}

private extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

enum Format {
    static func gigahertz(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)))
    }

    static func percent(_ share: Double) -> String {
        (share * 100).formatted(.number.precision(.fractionLength(0)))
    }

    static func degrees(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }

    /// Memory sizes use binary units labelled "GB", as everywhere else in macOS.
    static func gibibytes(_ bytes: Int64) -> String {
        (Double(bytes) / 1_073_741_824).formatted(.number.precision(.fractionLength(1)))
    }

    static func memory(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .memory))
    }

    static func sinceLaunch(_ bytes: Int64) -> String {
        "\(bytes.formatted(.byteCount(style: .file))) since launch"
    }

    /// Keeps about three significant digits, so slow traffic stays visible.
    static func megabytes(_ value: Double) -> String {
        let digits = value >= 100 ? 0 : value >= 10 ? 1 : 2
        return value.formatted(.number.precision(.fractionLength(digits)))
    }
}
