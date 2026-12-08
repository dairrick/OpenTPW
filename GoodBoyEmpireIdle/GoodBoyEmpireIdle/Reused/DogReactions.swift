import Foundation

// REUSED unchanged from the original Good Boy Empire project.

// ─────────────────────────────────────────────────────────────────────────────
//  DOG REACTIONS — what Diesel and Yeti do when something happens.
//
//  Each trigger lists possible reactions. When the trigger fires, every listed
//  dog reacts (one random line each, if the bubble chance rolls). This is pure
//  data: add lines, change poses, or add reactions without touching any logic.
//  The engine that plays these is Services/DogDirector.swift.
// ─────────────────────────────────────────────────────────────────────────────

enum ReactionTrigger: Hashable {
    case dig
    case rapidDigging
    case petted
    case purchase
    case bigPurchase
    case upgrade
    case yardBuilt
    case unlock
    case milestone
    case treasureFound
    case shinyAppeared
    case shinyClaimed
    case welcomeBack
    case chatter        // random ambient banter between the two dogs
}

struct DogReaction {
    let dog: DogID
    let pose: DogPose
    let lines: [String]
    /// 0...1 chance that a speech bubble appears (keeps frequent events from spamming).
    var bubbleChance: Double = 1
    /// A little hop/bounce when reacting.
    var hops: Bool = false
    /// Run over to the middle of the yard (towards the action).
    var approaches: Bool = false
}

enum DogReactions {
    static let table: [ReactionTrigger: [DogReaction]] = [
        .dig: [
            DogReaction(dog: .diesel, pose: .dig, lines: [
                "Dig dig dig!", "Smells like bones!", "I'm helping!", "Found one! …No. Wait. YES."
            ], bubbleChance: 0.08, hops: true),
        ],
        .rapidDigging: [
            DogReaction(dog: .diesel, pose: .excited, lines: ["ZOOMIES!", "FASTER! FASTER!", "Best. Day. EVER."], hops: true),
            DogReaction(dog: .yeti, pose: .excited, lines: ["Okay, this is fun.", "Fine. I'm excited too.", "Hm! Efficient."], hops: true),
        ],
        .petted: [
            DogReaction(dog: .diesel, pose: .happy, lines: [
                "I'm a very good boy.", "More pets, please.", "Is there a snack with this?", "Right behind the ears!"
            ], hops: true),
            DogReaction(dog: .yeti, pose: .happy, lines: [
                "Acceptable.", "You may continue.", "Not the ears. …Okay, the ears.", "I allow this."
            ], hops: true),
        ],
        .purchase: [
            DogReaction(dog: .diesel, pose: .celebrate, lines: [
                "NEW STUFF!", "Is it food? Can I eat it?", "Great buy. I'd know.", "Ooh! Ooh! Ooh!"
            ], bubbleChance: 0.6, hops: true),
        ],
        .bigPurchase: [
            DogReaction(dog: .yeti, pose: .inspect, lines: [
                "Let me inspect that.", "Hm. Adequate craftsmanship.", "I'll be reviewing this.", "Expensive. I approve."
            ], approaches: true),
            DogReaction(dog: .diesel, pose: .celebrate, lines: ["WE'RE RICH!", "This is the best day of my life. Again."], bubbleChance: 0.5, hops: true),
        ],
        .upgrade: [
            DogReaction(dog: .diesel, pose: .happy, lines: ["I feel stronger!", "Upgrade! Upgrade!"], bubbleChance: 0.6, hops: true),
            DogReaction(dog: .yeti, pose: .curious, lines: ["Smart.", "Finally, some strategy."], bubbleChance: 0.5),
        ],
        .yardBuilt: [
            DogReaction(dog: .diesel, pose: .celebrate, lines: ["The yard looks AMAZING!", "This is our kingdom!"], hops: true),
            DogReaction(dog: .yeti, pose: .inspect, lines: ["Acceptable renovations.", "The empire grows."], approaches: true),
        ],
        .unlock: [
            DogReaction(dog: .yeti, pose: .alert, lines: ["Something new. Suspicious.", "New thing spotted.", "I've noticed an opportunity."]),
        ],
        .milestone: [
            DogReaction(dog: .diesel, pose: .celebrate, lines: ["WE DID IT!", "Party! Is there cake?"], hops: true),
            DogReaction(dog: .yeti, pose: .celebrate, lines: ["As planned.", "Exceptional. Obviously."], hops: true),
        ],
        .treasureFound: [
            DogReaction(dog: .diesel, pose: .carry, lines: ["LOOK WHAT I FOUND!", "Treasure! Mine! Ours!"], hops: true),
            DogReaction(dog: .yeti, pose: .inspect, lines: ["Let me see that.", "Hm. Genuine."], approaches: true),
        ],
        .shinyAppeared: [
            DogReaction(dog: .yeti, pose: .alert, lines: ["Something shiny!", "Over there! Dig there!", "Did you see that?"]),
        ],
        .shinyClaimed: [
            DogReaction(dog: .diesel, pose: .dig, lines: ["JACKPOT!", "So many bones!"], hops: true),
            DogReaction(dog: .yeti, pose: .happy, lines: ["Told you.", "Good spotting. By me."], bubbleChance: 0.6),
        ],
        .welcomeBack: [
            DogReaction(dog: .diesel, pose: .greet, lines: ["YOU'RE BACK!", "I missed you SO much!", "We kept working! Mostly!"], hops: true),
            DogReaction(dog: .yeti, pose: .greet, lines: ["Oh. You're back.", "The empire was in good paws.", "You were gone 0 seconds too long."], hops: true),
        ],
        .chatter: [
            DogReaction(dog: .diesel, pose: .happy, lines: ["Yeti! Best friend!", "Wanna dig?", "Is it dinner yet?"], approaches: true),
            DogReaction(dog: .yeti, pose: .sit, lines: ["Personal space, Diesel.", "No.", "…Fine. One dig."]),
        ],
    ]
}
