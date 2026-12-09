import BreezeKit
import Foundation

/// Which thumb the user logs with. The bottom row mirrors to put
/// "Log set" under it.
enum Hand: String, CaseIterable, Sendable {
    case left, right
}

/// `UserDefaults` keys for per-device preferences, read with `@AppStorage`.
/// Settings and onboarding (build step 5) write them; until then the
/// defaults apply.
enum SettingsKey {
    /// A `WeightUnit` raw value. Default `WeightUnit.pounds`.
    static let unit = "unit"
    /// A `Hand` raw value. Default `Hand.right`.
    static let hand = "hand"
    /// Bool. Default true.
    static let haptics = "haptics"
    /// Bar weight in kilograms, or unset for `BarWeight.standard(for:)`.
    static let barWeightKilograms = "barWeightKilograms"
    /// Inactivity before a live workout ends, in seconds, or unset for
    /// `WorkoutRules.defaultAutoEndInterval`.
    static let autoEndInterval = "autoEndInterval"
}
