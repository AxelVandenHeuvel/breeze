import BreezeKit
import SwiftUI
import UIKit

/// Display text for weights and sets.
enum SetFormat {
    /// The weight without the unit: "225", or for bodyweight exercises "BW"
    /// or "BW+25".
    static func weight(_ weight: Weight, unit: WeightUnit, step: Double, equipment: Equipment) -> String {
        let value = weight.formatted(in: unit, step: step)
        guard equipment == .bodyweight else { return value }
        return weight == .zero ? String(localized: "BW") : String(localized: "BW+\(value)")
    }

    /// Whether the unit symbol belongs after `weight(...)`: not for bodyweight only.
    static func showsUnit(_ weight: Weight, equipment: Equipment) -> Bool {
        !(equipment == .bodyweight && weight == .zero)
    }

    /// "225 × 8", or "BW × 12".
    static func summary(_ set: SetSnapshot, unit: WeightUnit, step: Double, equipment: Equipment) -> String {
        "\(weight(set.weight, unit: unit, step: step, equipment: equipment)) × \(set.reps)"
    }

    /// "Today", "Yesterday", or a short date such as "Tue, Dec 1", with the
    /// year when it isn't this year: "Mon, Dec 1, 2025".
    static func day(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "Today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Yesterday")
        }
        let style = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day()
        if calendar.isDate(date, equalTo: now, toGranularity: .year) { return date.formatted(style) }
        return date.formatted(style.year())
    }

    /// "225 lb × 8".
    static func summaryWithUnit(_ set: SetSnapshot, unit: WeightUnit, step: Double, equipment: Equipment) -> String {
        let weightText = weight(set.weight, unit: unit, step: step, equipment: equipment)
        let unitText = showsUnit(set.weight, equipment: equipment) ? " \(unit.symbol)" : ""
        return "\(weightText)\(unitText) × \(set.reps)"
    }
}

extension SetType {
    var label: LocalizedStringResource {
        switch self {
        case .working: "Working"
        case .warmUp: "Warm-up"
        case .drop: "Drop set"
        case .failure: "To failure"
        }
    }

    /// A short badge for set rows. Working sets show none.
    var badge: LocalizedStringResource? {
        switch self {
        case .working: nil
        case .warmUp: "Warm-up"
        case .drop: "Drop"
        case .failure: "Failure"
        }
    }
}

extension RPE {
    /// "8", "8.5".
    var label: String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

extension Color {
    /// A color that follows light and dark mode.
    init(_ hex: TemplateColor.Hex) {
        self.init(
            uiColor: UIColor { traits in
                UIColor(rgb: traits.userInterfaceStyle == .dark ? hex.dark : hex.light)
            })
    }

    static func workout(_ workout: Workout) -> Color {
        Color(workout.template?.color.hex ?? TemplateColor.defaultWorkoutHex)
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

extension Workout {
    var displayName: String {
        template?.name ?? String(localized: "Workout")
    }

    /// When it happened: "Started 6:02 PM" while live, "6:02 – 7:15 PM" once
    /// ended, a single time for one ended as it started, and the day first
    /// when it isn't today.
    var timeSummary: String {
        let start = startedAt.formatted(date: .omitted, time: .shortened)
        let times: String =
            switch endedAt {
            case nil: String(localized: "Started \(start)")
            case let end? where end.timeIntervalSince(startedAt) < 60: start
            case let end?: "\(start) – \(end.formatted(date: .omitted, time: .shortened))"
            }
        guard !Calendar.current.isDateInToday(startedAt) else { return times }
        return "\(SetFormat.day(startedAt)) · \(times)"
    }
}

extension TemplateColor {
    /// The color's name, for VoiceOver.
    var label: LocalizedStringResource {
        switch self {
        case .red: "Red"
        case .orange: "Orange"
        case .amber: "Amber"
        case .yellow: "Yellow"
        case .lime: "Lime"
        case .green: "Green"
        case .teal: "Teal"
        case .cyan: "Cyan"
        case .blue: "Blue"
        case .indigo: "Indigo"
        case .purple: "Purple"
        case .pink: "Pink"
        }
    }
}
