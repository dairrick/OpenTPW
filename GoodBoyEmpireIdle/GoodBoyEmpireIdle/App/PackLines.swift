import Foundation

/// Speech lines for every dog that doesn't have its own lines in the reused
/// DogReactions table (the player's own dog, the breeds, Astro and Mildred).
/// Same shape as DogReactions: pure data, edit freely.
enum PackLines {
    struct Entry {
        let pose: DogPose
        let lines: [String]
        var bubbleChance: Double = 1
    }

    static let joined = [
        "Reporting for duty!", "I'm here! What did I miss?", "Let's get to work!",
        "Best job ever.", "Point me at the bones.",
    ]

    static let table: [ReactionTrigger: Entry] = [
        .purchase: Entry(pose: .happy, lines: ["Ooh, nice!", "More!", "Good buy!", "Wag wag wag!"], bubbleChance: 0.5),
        .bigPurchase: Entry(pose: .excited, lines: ["A whole new business!", "We're growing!", "This is huge!"]),
        .upgrade: Entry(pose: .happy, lines: ["Training pays off!", "Stronger every day!"], bubbleChance: 0.6),
        .yardBuilt: Entry(pose: .excited, lines: ["New territory!", "So much to sniff!", "The empire grows!"]),
        .unlock: Entry(pose: .curious, lines: ["What's that?", "Something new!"], bubbleChance: 0.7),
        .milestone: Entry(pose: .celebrate, lines: ["WE DID IT!", "Milestone!", "Party time!"]),
        .treasureFound: Entry(pose: .excited, lines: ["Buried treasure!", "Dig it up, dig it up!"]),
        .welcomeBack: Entry(pose: .greet, lines: ["You're back!", "We kept everything running!", "Missed you!"]),
        .petted: Entry(pose: .happy, lines: ["Good human.", "More pets please.", "Right there!"]),
    ]
}
