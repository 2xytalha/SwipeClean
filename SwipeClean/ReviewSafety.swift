import Foundation

struct ReviewRevision: Codable, Equatable {
    let modified: Date?
    let width: Int
    let height: Int
    let duration: Double
    let favorite: Bool
}

enum ReviewSafety {
    static func keeper(for selected: Set<String>, members: [String], alreadyMarked: Set<String>) -> String? {
        guard !selected.isEmpty, selected.isSubset(of: Set(members)) else { return nil }
        return members.first { !selected.contains($0) && !alreadyMarked.contains($0) }
    }
    static func validDeletion(selected: Set<String>, requiredKeepers: Set<String>, availableKeepers: Set<String>) -> Bool {
        !selected.isEmpty && requiredKeepers.isDisjoint(with: selected) && requiredKeepers.isSubset(of: availableKeepers)
    }
}
