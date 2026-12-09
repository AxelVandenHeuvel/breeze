import Foundation

/// An exercise as the app sees it: built-in or user-created.
public struct CatalogExercise: Identifiable, Hashable, Codable, Sendable {
    /// Prefix for IDs of user-created exercises, which are not in the bundled catalog.
    public static let customIDPrefix = "custom:"

    /// Stable ID. Built-in IDs are kebab-case slugs that never change once shipped.
    public let id: String
    public var name: String
    public var equipment: Equipment
    public var aliases: [String]

    public init(id: String, name: String, equipment: Equipment, aliases: [String] = []) {
        self.id = id
        self.name = name
        self.equipment = equipment
        self.aliases = aliases
    }

    public var isCustom: Bool { id.hasPrefix(Self.customIDPrefix) }

    public static func customID(_ uuid: UUID = UUID()) -> String {
        customIDPrefix + uuid.uuidString
    }
}

/// The read-only exercise catalog bundled with the app.
///
/// It is never copied into the synced store: CloudKit cannot enforce
/// uniqueness, so seeding it per device would create duplicates.
public enum BuiltInCatalog {
    /// All built-in exercises, loaded once from the bundled JSON.
    public static let exercises: [CatalogExercise] = {
        guard let url = Bundle.module.url(forResource: "catalog", withExtension: "json") else {
            preconditionFailure("catalog.json is missing from the BreezeKit bundle")
        }
        do {
            return try JSONDecoder().decode([CatalogExercise].self, from: Data(contentsOf: url))
        } catch {
            preconditionFailure("catalog.json failed to decode: \(error)")
        }
    }()
}

/// Looks up exercises by ID or by any name or alias, across built-ins,
/// custom exercises and user-added aliases.
public struct ExerciseIndex: Sendable {
    public private(set) var exercises: [CatalogExercise]
    private var byID: [String: Int]
    private var byName: [String: String]

    /// - Parameters:
    ///   - builtIns: The bundled catalog.
    ///   - customs: User-created exercises.
    ///   - extraAliases: User-added aliases keyed by exercise ID (built-in or custom).
    public init(
        builtIns: [CatalogExercise] = BuiltInCatalog.exercises,
        customs: [CatalogExercise] = [],
        extraAliases: [String: [String]] = [:]
    ) {
        var all = builtIns + customs
        for index in all.indices {
            let added = extraAliases[all[index].id] ?? []
            all[index].aliases += added.filter { !all[index].aliases.contains($0) }
        }
        exercises = all
        byID = Dictionary(all.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        byName = [:]
        // Names win over aliases; earlier entries (built-ins) win over later ones.
        for exercise in all {
            let key = NameNormalizer.normalize(exercise.name)
            if byName[key] == nil { byName[key] = exercise.id }
        }
        for exercise in all {
            for alias in exercise.aliases {
                let key = NameNormalizer.normalize(alias)
                if byName[key] == nil { byName[key] = exercise.id }
            }
        }
    }

    public func exercise(id: String) -> CatalogExercise? {
        byID[id].map { exercises[$0] }
    }

    /// Exact match on a normalized name or alias, also trying singular forms
    /// so "squats" finds "Squat". Fuzzy matching is left to the AI layer.
    public func resolve(_ name: String) -> CatalogExercise? {
        for candidate in NameNormalizer.candidates(for: name) {
            if let id = byName[candidate] { return exercise(id: id) }
        }
        return nil
    }

    /// Exercises whose name or an alias contains every word of `query`,
    /// best matches first: name prefix, then a name word prefix, then
    /// anywhere in the name, then aliases only. Ties sort by name.
    /// An empty query returns every exercise by name.
    public func search(_ query: String) -> [CatalogExercise] {
        let words = NameNormalizer.normalize(query).split(separator: " ").map(String.init)
        let ranked: [(rank: Int, exercise: CatalogExercise)] = exercises.compactMap { exercise in
            guard !words.isEmpty else { return (0, exercise) }
            let name = NameNormalizer.normalize(exercise.name)
            let aliases = exercise.aliases.map(NameNormalizer.normalize)
            let joinedQuery = words.joined(separator: " ")
            if name.hasPrefix(joinedQuery) { return (0, exercise) }
            if words.allSatisfy({ word in name.split(separator: " ").contains { $0.hasPrefix(word) } }) { return (1, exercise) }
            if words.allSatisfy(name.contains) { return (2, exercise) }
            if aliases.contains(where: { alias in words.allSatisfy(alias.contains) }) { return (3, exercise) }
            return nil
        }
        return ranked.sorted {
            $0.rank != $1.rank ? $0.rank < $1.rank : $0.exercise.name.localizedStandardCompare($1.exercise.name) == .orderedAscending
        }
        .map(\.exercise)
    }
}

/// Normalizes exercise names for matching.
public enum NameNormalizer {
    /// Lowercased, diacritics removed, punctuation turned into spaces, whitespace collapsed.
    public static func normalize(_ name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .init(identifier: "en_US"))
        let spaced = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(spaced).split(separator: " ").joined(separator: " ")
    }

    /// The normalized name, then variants with plural words made singular.
    static func candidates(for name: String) -> [String] {
        let normalized = normalize(name)
        let words = normalized.split(separator: " ").map(String.init)
        let singularLast = words.dropLast() + words.suffix(1).map(singular)
        let singularAll = words.map(singular)
        var result = [normalized]
        for variant in [singularLast.joined(separator: " "), singularAll.joined(separator: " ")]
        where !result.contains(variant) {
            result.append(variant)
        }
        return result
    }

    private static func singular(_ word: String) -> String {
        guard word.count >= 3, word.hasSuffix("s"), !word.hasSuffix("ss") else { return word }
        if word.hasSuffix("ies") { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ches") || word.hasSuffix("shes") || word.hasSuffix("sses") {
            return String(word.dropLast(2))
        }
        return String(word.dropLast())
    }
}
