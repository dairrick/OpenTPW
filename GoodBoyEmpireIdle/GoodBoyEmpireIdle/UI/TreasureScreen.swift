import SwiftUI
import IdleEngine

/// Prestige: "Bury the Bones". Diesel buries the empire's fortune in the
/// backyard. You start over, but the Buried Treasure stays down there forever,
/// making every business earn more.
struct TreasureScreen: View {
    @EnvironmentObject var store: GameStore
    @State private var confirming = false

    var body: some View {
        let s = store.state
        let sim = store.sim
        let cur = store.config.currency
        let claimable = sim.claimablePedigree(s)
        let canBury = sim.canPrestige(s)
        let bonusNow = sim.prestigeMultiplier(s)
        var after = s
        after.pedigree += claimable
        let bonusAfter = sim.prestigeMultiplier(after)
        let minRun = store.config.prestige.minRunEarnings

        return ScrollView {
            VStack(spacing: 12) {
                HStack(alignment: .bottom, spacing: 12) {
                    DogSpriteView(dog: .diesel, pose: .dig, height: 90).frame(width: 90)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(cur.prestigeAction).font(.game(.title2, weight: .heavy)).foregroundStyle(Theme.ink)
                        Text("Diesel buries your fortune in the backyard. You start the empire over, but the \(cur.prestige) stays buried forever and every business earns more.")
                            .font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .gameCard(tint: Theme.bone)

                HStack(spacing: 10) {
                    statTile(title: "Buried now", value: BigNumber.format(s.pedigree), detail: "\(NumberFormatting.multiplier(bonusNow)) profit")
                    statTile(title: "Ready to bury", value: "+\(BigNumber.format(claimable))", detail: "\(NumberFormatting.multiplier(bonusAfter)) after")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Progress").font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                    if s.runEarnings < minRun {
                        Text("Earn \(BigNumber.format(minRun)) \(cur.primary) this run to unlock burying (\(BigNumber.format(s.runEarnings)) so far).")
                            .font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                        GameProgressBar(value: s.runEarnings / minRun, tint: Theme.bone, height: 10)
                    } else {
                        let next = sim.lifetimeForNextPedigree(s)
                        Text("Next \(cur.prestige) at \(BigNumber.format(next)) lifetime \(cur.primary). Each one adds +\(BigNumber.percent(store.config.prestige.profitBonusPerPoint)) profit to every business, forever.")
                            .font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .gameCard()

                HStack(alignment: .top, spacing: 10) {
                    listCard(title: "Starts over", icon: "arrow.counterclockwise", tint: Theme.diesel, items: [
                        "\(cur.primary) in every territory",
                        "Business levels",
                        "Pup Crews"
                    ])
                    listCard(title: "You keep", icon: "lock.shield.fill", tint: Theme.leaf, items: [
                        "\(cur.prestige) (and its bonus)",
                        "Dogs, their levels and jobs",
                        "Opened territories",
                        cur.premium,
                        "Boosts, purchases, achievements"
                    ])
                }

                Button {
                    confirming = true
                } label: {
                    Label("\(cur.prestigeAction) for +\(BigNumber.format(claimable))", systemImage: "shippingbox.and.arrow.backward.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ChunkyButtonStyle(tint: Theme.bone, enabled: canBury))
                .disabled(!canBury)

                if canBury && claimable < max(5, s.pedigree * 0.5) {
                    Text("Tip: burying is strongest when it at least doubles your current bonus. Waiting a bit longer pays off.")
                        .font(.game(.caption)).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                }
            }
            .padding(16)
        }
        .confirmationDialog("\(cur.prestigeAction)?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Bury +\(BigNumber.format(claimable)) \(cur.prestige)", role: .destructive) { store.prestige() }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("Your businesses, Pup Crews and \(cur.primary) start over. Your dogs, territories and \(cur.premium) stay. Profit becomes \(NumberFormatting.multiplier(bonusAfter)).")
        }
    }

    private func statTile(title: String, value: String, detail: String) -> some View {
        VStack(spacing: 4) {
            Text(title.uppercased()).font(.game(.caption2, weight: .heavy)).foregroundStyle(Theme.inkSoft)
            Text(value).font(.game(.title, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(detail).font(.game(.caption, weight: .bold)).foregroundStyle(Theme.bone)
        }
        .frame(maxWidth: .infinity)
        .gameCard(padding: 12)
    }

    private func listCard(title: String, icon: String, tint: Color, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.game(.subheadline, weight: .heavy)).foregroundStyle(tint)
            ForEach(items, id: \.self) { item in
                Text("• \(item)").font(.game(.caption)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .gameCard(tint: tint, padding: 12)
    }
}
