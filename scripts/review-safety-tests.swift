import Foundation

@main
struct ReviewSafetyTests {
    static func main() throws {
        func check(_ condition: @autoclosure () -> Bool, _ name: String) {
            guard condition() else { fatalError("FAILED: " + name) }
            print("PASS: " + name)
        }
        check(ReviewSafety.keeper(for: ["a"], members: ["a","b"], alreadyMarked: []) == "b", "one keeper")
        check(ReviewSafety.keeper(for: ["a","b"], members: ["a","b"], alreadyMarked: []) == nil, "cannot mark entire group")
        check(ReviewSafety.keeper(for: ["b"], members: ["a","b"], alreadyMarked: ["a"]) == nil, "cannot mark last unmarked")
        check(ReviewSafety.keeper(for: ["a"], members: ["a","b","c"], alreadyMarked: ["b"]) == "c", "skip previously marked")
        check(ReviewSafety.keeper(for: ["other"], members: ["a","b"], alreadyMarked: []) == nil, "outside group")
        check(ReviewSafety.keeper(for: [], members: ["a","b"], alreadyMarked: []) == nil, "empty selection")
        check(ReviewSafety.validDeletion(selected: ["a"], requiredKeepers: ["b"], availableKeepers: ["b"]), "valid keeper")
        check(!ReviewSafety.validDeletion(selected: ["a","b"], requiredKeepers: ["b"], availableKeepers: ["b"]), "keeper included in deletion")
        check(!ReviewSafety.validDeletion(selected: ["a"], requiredKeepers: ["b"], availableKeepers: []), "keeper disappeared")
        check(!ReviewSafety.validDeletion(selected: [], requiredKeepers: [], availableKeepers: []), "empty deletion")
        let revision = ReviewRevision(modified: Date(timeIntervalSince1970: 100), width: 100, height: 200, duration: 0, favorite: false)
        let encoded = try JSONEncoder().encode(revision)
        let decoded = try JSONDecoder().decode(ReviewRevision.self, from: encoded)
        check(revision == decoded, "snapshot roundtrip")
        check(revision != ReviewRevision(modified: Date(timeIntervalSince1970: 101), width: 100, height: 200, duration: 0, favorite: false), "edited revision")
        check(revision != ReviewRevision(modified: revision.modified, width: 100, height: 200, duration: 0, favorite: true), "favorite changed")
        check(revision != ReviewRevision(modified: revision.modified, width: 90, height: 200, duration: 0, favorite: false), "dimensions changed")
        print("14 review safety tests passed")
    }
}
