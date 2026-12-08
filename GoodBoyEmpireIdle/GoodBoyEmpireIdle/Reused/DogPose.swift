import Foundation

// REUSED unchanged from the original Good Boy Empire project.

/// Every pose a dog can be shown in.
///
/// HOW ART IS FOUND
/// The image for a pose is named "<dog>_<pose>", e.g. "diesel_dig" or "yeti_sleepy",
/// and lives in Assets.xcassets/Characters/<Dog>/.
///
/// If an image doesn't exist yet, the game walks the `fallback` chain until it finds
/// one that does: `dig` → `excited` → `idle`. So you can add new poses to this list
/// TODAY and the game keeps working with the 7 drawn poses; the moment you drop
/// "diesel_dig.png" into the asset catalog, Diesel starts using it. No code changes.
///
/// To add a brand-new pose: add a case, give it a fallback, then use it in
/// Content/DogReactions.swift.
enum DogPose: String, CaseIterable, Codable {
    // Drawn today (from the supplied pose sheets)
    case idle, sit, lay, happy, excited, curious, sleepy
    // Planned: these fall back to a drawn pose until art exists
    case sniff, dig, run, celebrate, carry, beg, inspect, greet, alert, wagging

    /// The next pose to try when this one has no art.
    var fallback: DogPose? {
        switch self {
        case .idle: return nil
        case .sit, .lay, .happy, .excited, .curious: return .idle
        case .sleepy: return .lay
        case .sniff: return .curious
        case .dig: return .excited
        case .run: return .excited
        case .celebrate: return .happy
        case .carry: return .happy
        case .beg: return .sit
        case .inspect: return .curious
        case .greet: return .happy
        case .alert: return .curious
        case .wagging: return .happy
        }
    }

    /// The ordered list of poses to try, starting with this one and ending at `.idle`.
    var resolutionChain: [DogPose] {
        var chain: [DogPose] = [self]
        var current = self
        while let next = current.fallback, !chain.contains(next) {
            chain.append(next)
            current = next
        }
        return chain
    }

    func assetName(for dog: DogID) -> String { "\(dog.rawValue)_\(rawValue)" }

    var displayName: String { rawValue.capitalized }
}
