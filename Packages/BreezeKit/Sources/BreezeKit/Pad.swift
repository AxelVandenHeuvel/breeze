import Foundation

/// The weight and reps shown on the pad, ready to log.
public struct PadValues: Hashable, Sendable {
    public static let repsRange = 1...100
    /// Reps for an exercise that has never been logged.
    public static let defaultReps = 8

    public private(set) var weight: Weight
    public private(set) var reps: Int

    /// Clamps weight to 0 or more and reps to `repsRange`.
    public init(weight: Weight, reps: Int) {
        self.weight = max(weight, .zero)
        self.reps = min(max(reps, Self.repsRange.lowerBound), Self.repsRange.upperBound)
    }

    /// Moves the weight by whole steps in the display unit.
    ///
    /// The result lands on the step grid, so a weight logged in another unit
    /// snaps to the nearest step on its first move. Weight never goes below 0.
    public func adjustingWeight(bySteps steps: Int, step: Double, unit: WeightUnit) -> PadValues {
        guard steps != 0, step > 0 else { return self }
        let current = weight.displayValue(in: unit, step: step)
        let next = max(0, current + Double(steps) * step)
        guard next != current else { return self }
        return PadValues(weight: Weight(next, unit), reps: reps)
    }

    /// Moves the reps by whole steps, staying within `repsRange`.
    public func adjustingReps(bySteps steps: Int) -> PadValues {
        PadValues(weight: weight, reps: reps + steps)
    }

    /// Weight milestones get a stronger haptic: every ten steps above zero,
    /// for example every 50 lb with a 5 lb step.
    public static func isWeightMilestone(_ displayValue: Double, step: Double) -> Bool {
        guard step > 0, displayValue > 0 else { return false }
        let steps = displayValue / step
        return abs(steps.rounded() - steps) < 0.001 && Int(steps.rounded()) % 10 == 0
    }

    /// Reps milestones get a stronger haptic: every 5 reps.
    public static func isRepsMilestone(_ reps: Int) -> Bool {
        reps % 5 == 0
    }
}

/// Turns a drag on the pad into weight or reps steps.
///
/// Vertical drags change weight (up is heavier) and horizontal drags change
/// reps (right is more). The axis locks after the first movement, each step
/// is a fixed distance, and fast drags cover more steps per point.
public struct PadTracker: Sendable {
    public enum Axis: Sendable {
        case weight, reps
    }

    /// Distances in points and speeds in points per second. Tuned on a
    /// physical device.
    public struct Configuration: Sendable {
        /// Movement needed before the axis locks.
        public var lockDistance: Double
        public var weightStepDistance: Double
        public var repsStepDistance: Double
        /// Below this speed a step is exactly one step distance.
        public var accelerationStartSpeed: Double
        /// At and above this speed a step needs `1 / maxMultiplier` of the distance.
        public var accelerationFullSpeed: Double
        public var maxMultiplier: Double

        public init(
            lockDistance: Double = 8,
            weightStepDistance: Double = 16,
            repsStepDistance: Double = 28,
            accelerationStartSpeed: Double = 500,
            accelerationFullSpeed: Double = 2_000,
            maxMultiplier: Double = 4
        ) {
            self.lockDistance = lockDistance
            self.weightStepDistance = weightStepDistance
            self.repsStepDistance = repsStepDistance
            self.accelerationStartSpeed = accelerationStartSpeed
            self.accelerationFullSpeed = accelerationFullSpeed
            self.maxMultiplier = maxMultiplier
        }
    }

    public let configuration: Configuration
    /// Nil until the drag has moved `lockDistance`.
    public private(set) var axis: Axis?
    private var lastPosition: Double = 0
    private var pending: Double = 0

    public init(configuration: Configuration = Configuration()) {
        self.configuration = configuration
    }

    /// Feeds the drag's cumulative translation since touch down (x right,
    /// y down, as UIKit and SwiftUI report it) and its current velocity.
    /// Returns the whole steps to apply along the locked axis: positive means
    /// heavier or more reps.
    public mutating func update(translationX: Double, translationY: Double, velocityX: Double, velocityY: Double) -> Int {
        if axis == nil {
            guard (translationX * translationX + translationY * translationY).squareRoot() >= configuration.lockDistance else {
                return 0
            }
            axis = abs(translationY) >= abs(translationX) ? .weight : .reps
        }
        let isWeight = axis == .weight
        let position = isWeight ? -translationY : translationX
        let speed = abs(isWeight ? velocityY : velocityX)
        pending += (position - lastPosition) * multiplier(forSpeed: speed)
        lastPosition = position

        let distance = isWeight ? configuration.weightStepDistance : configuration.repsStepDistance
        let steps = Int(pending / distance)
        pending -= Double(steps) * distance
        return steps
    }

    /// How many points of travel each point of finger movement counts as.
    public func multiplier(forSpeed speed: Double) -> Double {
        let start = configuration.accelerationStartSpeed
        let full = configuration.accelerationFullSpeed
        guard speed > start, full > start else { return 1 }
        let progress = min((speed - start) / (full - start), 1)
        return 1 + progress * (configuration.maxMultiplier - 1)
    }
}
