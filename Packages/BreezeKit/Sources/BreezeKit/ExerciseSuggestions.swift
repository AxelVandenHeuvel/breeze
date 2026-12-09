import Foundation

/// Thumb-reachable suggestions for "Add movement".
public enum ExerciseSuggestions {
    /// - Parameters:
    ///   - current: The exercise currently on screen, if any.
    ///   - history: Exercise IDs of past workouts in workout order, most recent workout first.
    ///   - excluding: Exercises already in this workout.
    /// - Returns: Exercises most often done right after `current`, then
    ///   recently done exercises, without duplicates.
    public static func suggest(current: String?, history: [[String]], excluding: Set<String>, limit: Int = 8) -> [String] {
        var result: [String] = []
        var seen = excluding

        func add(_ id: String) {
            guard result.count < limit, !seen.contains(id) else { return }
            seen.insert(id)
            result.append(id)
        }

        if let current {
            var counts: [String: Int] = [:]
            var firstSeen: [String: Int] = [:]
            for (rank, workout) in history.enumerated() {
                guard let index = workout.firstIndex(of: current), workout.indices.contains(index + 1) else { continue }
                let next = workout[index + 1]
                counts[next, default: 0] += 1
                firstSeen[next] = firstSeen[next] ?? rank
            }
            let followers = counts.keys.sorted {
                counts[$0] != counts[$1] ? counts[$0]! > counts[$1]! : firstSeen[$0]! < firstSeen[$1]!
            }
            followers.forEach(add)
        }
        history.joined().forEach(add)
        return result
    }
}
