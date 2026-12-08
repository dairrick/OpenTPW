import Foundation

// Small shims so files reused verbatim from the original Good Boy Empire project
// (Reused/) compile unchanged in this alternative target.

/// Typed dog identifier (same definition as the original Models/Identifiers.swift).
/// In this target a DogID's raw value is the manager id from economy.json.
struct DogID: RawRepresentable, Hashable, Codable, ExpressibleByStringLiteral, CustomStringConvertible {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    init(stringLiteral value: String) { self.rawValue = value }
    var description: String { rawValue }
}

extension DogID {
    static let diesel: DogID = "diesel"
    static let yeti: DogID = "yeti"
}

/// The original project's currency words, used by the reused Components.swift.
/// In this target the names come from economy.json; these must match it.
enum GameConfig {
    enum Currency {
        static let singular = "Bone"
        static let plural = "Bones"
    }
}
