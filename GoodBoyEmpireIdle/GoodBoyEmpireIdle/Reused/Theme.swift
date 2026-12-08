import SwiftUI

// REUSED from the original Good Boy Empire project (Views/Components/Theme.swift).
// Change: rarity colors are keyed by the config's rarity strings.

/// Colors and fonts for the whole game.
/// Colors come from Assets.xcassets/UI (each has a light and dark version),
/// so menus stay readable in dark mode. Change a color there, not here.
enum Theme {
    static let background = Color("Cream")
    static let card = Color("Card")
    static let ink = Color("Ink")
    static let inkSoft = Color("InkSoft")
    static let diesel = Color("DieselOrange")
    static let yeti = Color("YetiBlue")
    static let bone = Color("BoneGold")
    static let leaf = Color("Leaf")

    static func color(for dog: DogID) -> Color {
        dog == .yeti ? yeti : diesel
    }

    /// Manager rarity labels come from economy.json ("Founder", "Rare", ...).
    static func color(forRarity rarity: String) -> Color {
        switch rarity.lowercased() {
        case "founder": return diesel
        case "rare": return Color(red: 0.25, green: 0.47, blue: 0.80)
        case "epic": return Color(red: 0.55, green: 0.33, blue: 0.75)
        case "legendary": return Color(red: 0.86, green: 0.58, blue: 0.10)
        default: return Color(red: 0.55, green: 0.50, blue: 0.45)
        }
    }

    static let cornerRadius: CGFloat = 20
}

extension Font {
    /// Rounded, Dynamic-Type-friendly font used across the game.
    static func game(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

extension View {
    /// Standard warm card look.
    func gameCard(tint: Color? = nil, padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .fill(Theme.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                            .fill((tint ?? .clear).opacity(0.10))
                    )
                    .shadow(color: Theme.ink.opacity(0.10), radius: 0, x: 0, y: 3)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder((tint ?? Theme.ink).opacity(0.14), lineWidth: 1.5)
            )
    }
}
