import Foundation
import Testing

@testable import BreezeKit

struct ExerciseCatalogTests {
    let catalog = BuiltInCatalog.exercises

    @Test func loadsBundledCatalog() {
        #expect(catalog.count >= 150)
    }

    @Test func idsAreUniqueStableSlugs() {
        let ids = catalog.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ids {
            #expect(id.range(of: "^[a-z0-9]+(-[a-z0-9]+)*$", options: .regularExpression) != nil, "bad id \(id)")
        }
    }

    /// Every name and alias must point to exactly one exercise, or the
    /// resolver would silently pick one.
    @Test func namesAndAliasesNeverCollide() {
        var owner: [String: String] = [:]
        for exercise in catalog {
            for name in [exercise.name] + exercise.aliases {
                let key = NameNormalizer.normalize(name)
                if let existing = owner[key], existing != exercise.id {
                    Issue.record("\"\(name)\" is used by both \(existing) and \(exercise.id)")
                }
                owner[key] = exercise.id
            }
        }
    }

    @Test func resolvesNamesAliasesAndPlurals() {
        let index = ExerciseIndex()
        #expect(index.resolve("Back Squat")?.id == "back-squat")
        #expect(index.resolve("squats")?.id == "back-squat")
        #expect(index.resolve("ATG squat")?.id == "back-squat")
        #expect(index.resolve("rdl")?.id == "romanian-deadlift")
        #expect(index.resolve("incline db press")?.id == "incline-dumbbell-press")
        #expect(index.resolve("Pull-ups")?.id == "pull-up")
        #expect(index.resolve("farmers walk")?.id == "farmer-s-carry")
        #expect(index.resolve("underwater basket weaving") == nil)
    }

    @Test func includesCustomsAndUserAliases() {
        let custom = CatalogExercise(id: CatalogExercise.customID(), name: "Viking Press", equipment: .machine)
        let index = ExerciseIndex(
            customs: [custom],
            extraAliases: ["back-squat": ["the big one"], custom.id: ["viking"]]
        )
        #expect(index.resolve("the big one")?.id == "back-squat")
        #expect(index.resolve("viking")?.id == custom.id)
        #expect(index.resolve("Viking Press")?.isCustom == true)
        #expect(index.exercise(id: "back-squat")?.aliases.contains("the big one") == true)
    }

    @Test func builtInNamesWinOverCustomAliases() {
        let custom = CatalogExercise(id: CatalogExercise.customID(), name: "My Bench", equipment: .barbell, aliases: ["Deadlift"])
        let index = ExerciseIndex(customs: [custom])
        #expect(index.resolve("deadlift")?.id == "deadlift")
    }

    @Test func normalizerFoldsCaseAccentsAndPunctuation() {
        #expect(NameNormalizer.normalize("  Farmer's   CARRY ") == "farmer s carry")
        #expect(NameNormalizer.normalize("Pull-Up") == "pull up")
        #expect(NameNormalizer.normalize("Café Press") == "cafe press")
    }
}
