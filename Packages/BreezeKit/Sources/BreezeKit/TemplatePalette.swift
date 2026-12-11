import Foundation

/// The curated template colors. Stored by raw value so the palette can be
/// retuned without migrating data.
public enum TemplateColor: String, Codable, CaseIterable, Sendable {
    case red, orange, amber, yellow, lime, green, teal, cyan, blue, indigo, purple, pink

    /// Reserved for workouts with no template. Not offered for templates.
    public static let defaultWorkoutHex = Hex(light: 0x8E8E93, dark: 0x8E8E93)

    public struct Hex: Hashable, Sendable {
        public let light: UInt32
        public let dark: UInt32

        /// Whether a mark drawn on this color, such as a checkmark, should be
        /// dark rather than white to stay readable.
        public func wantsDarkMark(inDarkMode: Bool) -> Bool {
            Self.relativeLuminance(inDarkMode ? dark : light) > 0.4
        }

        /// WCAG relative luminance of a 0xRRGGBB color, from 0 (black) to 1 (white).
        static func relativeLuminance(_ rgb: UInt32) -> Double {
            func linear(_ channel: UInt32) -> Double {
                let value = Double(channel & 0xFF) / 255
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(rgb >> 16) + 0.7152 * linear(rgb >> 8) + 0.0722 * linear(rgb)
        }
    }

    /// Tuned for distinctness on both light and dark backgrounds.
    public var hex: Hex {
        switch self {
        case .red: Hex(light: 0xE5484D, dark: 0xFF6369)
        case .orange: Hex(light: 0xF76B15, dark: 0xFF801F)
        case .amber: Hex(light: 0xE2A336, dark: 0xFFCA16)
        case .yellow: Hex(light: 0xC9B200, dark: 0xF5E147)
        case .lime: Hex(light: 0x7CB518, dark: 0xBDEE63)
        case .green: Hex(light: 0x30A46C, dark: 0x3DD68C)
        case .teal: Hex(light: 0x12A594, dark: 0x0BD8B6)
        case .cyan: Hex(light: 0x00A2C7, dark: 0x4CCCE6)
        case .blue: Hex(light: 0x0090FF, dark: 0x70B8FF)
        case .indigo: Hex(light: 0x3E63DD, dark: 0x849DFF)
        case .purple: Hex(light: 0x8E4EC6, dark: 0xD19DFF)
        case .pink: Hex(light: 0xD6409F, dark: 0xFF8DCC)
        }
    }

    /// The first palette color no existing template uses, or the least used one
    /// when every color is taken.
    public static func suggestion(excluding used: [TemplateColor]) -> TemplateColor {
        let counts = Dictionary(used.map { ($0, 1) }, uniquingKeysWith: +)
        return allCases.min { (counts[$0] ?? 0) < (counts[$1] ?? 0) }!
    }
}
