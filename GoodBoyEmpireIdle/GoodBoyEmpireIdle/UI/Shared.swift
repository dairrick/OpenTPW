import SwiftUI
import UIKit
import IdleEngine

extension Color {
    /// "#RRGGBB" from economy.json.
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}

/// Plain-English descriptions of config conditions ("Own 4 businesses in The Backyard").
enum ConditionText {
    static func describe(_ c: Condition, config: EconomyConfig) -> String {
        let territoryName = c.target.flatMap { config.territory($0)?.name } ?? "this territory"
        let n = BigNumber.format(c.value)
        switch c.kind {
        case .always: return "Available"
        case .never: return "Tap to continue"
        case .lifetimeEarnings: return "Earn \(n) \(config.currency.primary) in total"
        case .runEarnings: return "Earn \(n) \(config.currency.primary) this run"
        case .territoryEarnings: return "Earn \(n) \(config.currency.primary) in \(territoryName)"
        case .businessLevel:
            let name = c.target.flatMap { id in config.territories.flatMap(\.businesses).first { $0.id == id }?.name } ?? "a business"
            return c.value <= 1 ? "Open \(name)" : "Reach level \(n) on \(name)"
        case .businessesOwned: return "Own \(n) businesses in \(territoryName)"
        case .totalLevels: return "Reach \(n) total levels in \(territoryName)"
        case .managersRecruited: return "Have \(n) dogs in your pack"
        case .prestigeCount: return "\(config.currency.prestigeAction) \(n) time(s)"
        case .territoryUnlocked: return "Open \(territoryName)"
        case .dogsOwned: return "Have \(n) dogs in your kennel"
        case .breedsCollected: return "Discover \(n) breeds"
        case .careerLevel: return "Promote a dog \(n) time(s)"
        case .itemsOwned: return "Own \(n) wardrobe items"
        case .collectionsCompleted: return "Complete \(n) wardrobe collection(s)"
        }
    }
}

/// Round dog portrait: head and shoulders cut from the real sprite when art
/// exists (Diesel, Yeti), otherwise the code-drawn face (placeholder art).
struct DogAvatar: View {
    @EnvironmentObject var store: GameStore
    let manager: ManagerConfig
    var size: CGFloat = 44
    var pose: DogPose = .idle
    var dimmed = false

    var body: some View {
        let dog = DogID(rawValue: manager.id)
        let portrait = store.sim.portrait(manager, store.state)
        let tint = store.tint(for: manager.id)
        ZStack {
            Circle().fill(tint.opacity(0.18))
            if let art = PoseLibrary.image(for: dog, pose: pose) {
                Image(uiImage: art.image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: size * 1.05, height: size * 1.05, alignment: .top)
                    .offset(y: size * 0.08)
                    .clipShape(Circle())
            } else {
                DrawnDogHead(portrait: portrait, size: size * 0.92)
                    .offset(y: size * 0.04)
                    .clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(tint.opacity(0.9), lineWidth: max(1.5, size * 0.05)))
        .saturation(dimmed ? 0 : 1)
        .opacity(dimmed ? 0.5 : 1)
        .accessibilityLabel(store.dogName(manager.id))
    }
}

/// Up to three overlapping dog faces plus "+N" (used on business rows).
struct DogStack: View {
    let managers: [ManagerConfig]
    var size: CGFloat = 30

    var body: some View {
        HStack(spacing: -size * 0.35) {
            ForEach(managers.prefix(3)) { m in DogAvatar(manager: m, size: size) }
            if managers.count > 3 {
                Text("+\(managers.count - 3)")
                    .font(.game(.caption2, weight: .heavy)).foregroundStyle(Theme.ink)
                    .frame(width: size, height: size)
                    .background(Circle().fill(Theme.card))
                    .overlay(Circle().strokeBorder(Theme.ink.opacity(0.2)))
            }
        }
    }
}

/// Small capsule used for "DEV MOCK", "SPECIALIST", etc.
struct Pill: View {
    let text: String
    var tint: Color = Theme.inkSoft
    var body: some View {
        Text(text.uppercased())
            .font(.game(.caption2, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(tint))
    }
}

struct GoldenBoneIcon: View {
    var size: CGFloat = 18
    var body: some View {
        BoneIcon(size: size)
            .colorMultiply(Color(red: 1.0, green: 0.82, blue: 0.25))
            .shadow(color: Theme.bone.opacity(0.6), radius: 2)
    }
}

/// Small rounded icon tile for businesses and store items (SF Symbol placeholder art).
struct SymbolTile: View {
    let symbol: String
    let colorHex: String
    var size: CGFloat = 56

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(Color(hex: colorHex).gradient)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.44, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
            )
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension ManagerStats {
    /// "+100% profit · +50% speed" style summary (only non-zero stats).
    func summary(includeOffline: Bool = true) -> String {
        var parts: [String] = []
        if profit > 0 { parts.append("+\(BigNumber.percent(profit)) profit") }
        if speed > 0 { parts.append("+\(BigNumber.percent(speed)) speed") }
        if discount > 0 { parts.append("-\(BigNumber.percent(discount)) upgrade cost") }
        if includeOffline && offlineHours > 0 { parts.append("+\(BigNumber.multiplier(offlineHours))h offline") }
        return parts.isEmpty ? "No bonuses" : parts.joined(separator: " · ")
    }
}
