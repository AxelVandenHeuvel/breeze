import Foundation

/// The account-wide display unit.
public enum WeightUnit: String, Codable, CaseIterable, Sendable {
    case pounds = "lb"
    case kilograms = "kg"

    /// Exact international definition of the avoirdupois pound.
    public static let kilogramsPerPound = 0.453_592_37

    public var symbol: String { rawValue }
}

/// A weight, always stored in kilograms at full precision.
///
/// Conversion and rounding happen only for display, so switching the
/// account unit converts history without accumulating rounding error.
public struct Weight: Hashable, Comparable, Codable, Sendable {
    public var kilograms: Double

    public init(kilograms: Double) {
        self.kilograms = kilograms
    }

    public init(_ value: Double, _ unit: WeightUnit) {
        switch unit {
        case .kilograms: kilograms = value
        case .pounds: kilograms = value * WeightUnit.kilogramsPerPound
        }
    }

    public static let zero = Weight(kilograms: 0)

    /// The exact value in the given unit.
    public func value(in unit: WeightUnit) -> Double {
        switch unit {
        case .kilograms: kilograms
        case .pounds: kilograms / WeightUnit.kilogramsPerPound
        }
    }

    /// The value in the given unit, rounded to the nearest multiple of `step`.
    ///
    /// A non-positive step disables rounding to steps and rounds to two decimals.
    public func displayValue(in unit: WeightUnit, step: Double) -> Double {
        let raw = value(in: unit)
        guard step > 0 else { return (raw * 100).rounded() / 100 }
        let rounded = (raw / step).rounded() * step
        // Strip binary noise such as 102.49999999.
        return (rounded * 1_000).rounded() / 1_000
    }

    /// Formatted for display, e.g. "225" or "102.5", without the unit symbol.
    public func formatted(in unit: WeightUnit, step: Double) -> String {
        Self.format(displayValue(in: unit, step: step))
    }

    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    public static func < (lhs: Weight, rhs: Weight) -> Bool {
        lhs.kilograms < rhs.kilograms
    }
}
