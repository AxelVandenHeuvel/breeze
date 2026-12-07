import Foundation

/// Workout lifecycle rules, kept free of persistence so they can be unit tested.
public enum WorkoutRules {
    /// A calendar day holds at most this many workouts.
    public static let maxWorkoutsPerDay = 4

    /// Default inactivity period after which a live workout ends on its own.
    public static let defaultAutoEndInterval: TimeInterval = 4 * 60 * 60

    /// The end date a live workout should get, or nil if it is still live.
    ///
    /// A workout auto-ends once `interval` has passed since its last activity,
    /// and its end is backdated to that last activity.
    /// - Parameters:
    ///   - startedAt: When the workout started.
    ///   - lastSetAt: When its most recent set was logged, if any.
    public static func autoEndDate(
        startedAt: Date,
        lastSetAt: Date?,
        now: Date,
        interval: TimeInterval = defaultAutoEndInterval
    ) -> Date? {
        let lastActivity = max(startedAt, lastSetAt ?? startedAt)
        return now.timeIntervalSince(lastActivity) >= interval ? lastActivity : nil
    }

    /// Whether another workout can be added to a day that already has `count`.
    public static func canAddWorkout(toDayWith count: Int) -> Bool {
        count < maxWorkoutsPerDay
    }

    /// When a template is removed from a workout, exercises with no logged
    /// sets are deleted. Returns the IDs of entries to delete.
    public static func entriesToRemoveOnTemplateUnlink<ID: Hashable>(
        _ entries: [(id: ID, loggedSetCount: Int)]
    ) -> [ID] {
        entries.filter { $0.loggedSetCount == 0 }.map(\.id)
    }

    /// Templates ordered for the "Start template" list: never-used first, then
    /// least recently used, ties broken by name.
    public static func templatesByLongestUnused<T>(
        _ templates: [T],
        lastUsed: (T) -> Date?,
        name: (T) -> String
    ) -> [T] {
        templates.sorted { lhs, rhs in
            switch (lastUsed(lhs), lastUsed(rhs)) {
            case (nil, nil): name(lhs).localizedStandardCompare(name(rhs)) == .orderedAscending
            case (nil, _): true
            case (_, nil): false
            case (let left?, let right?):
                left == right
                    ? name(lhs).localizedStandardCompare(name(rhs)) == .orderedAscending
                    : left < right
            }
        }
    }
}
