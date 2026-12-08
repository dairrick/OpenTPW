import SwiftUI
import IdleEngine

/// Boosts, time warps, specials and premium currency. Every rewarded ad and
/// purchase goes through the monetization seams; in DEBUG they are mocks and
/// are labelled "DEV MOCK" so nobody mistakes them for live integrations.
struct StoreScreen: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        let cfg = store.config
        let sections = orderedSections()
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !store.ads.isLive || !store.purchases.isLive {
                    Label(mockNote, systemImage: "hammer.fill")
                        .font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                        .gameCard(padding: 10)
                }

                SectionTitle(title: "Boosts", subtitle: "Stack time up to each boost's limit. Profit and speed boosts multiply together.")
                ForEach(cfg.boosts) { b in BoostRow(boost: b) }

                ForEach(sections, id: \.self) { section in
                    SectionTitle(title: section)
                    ForEach(cfg.storeItems.filter { $0.section == section }) { item in StoreItemRow(item: item) }
                }

                Button("Restore Purchases") { Task { await store.restorePurchases() } }
                    .font(.game(.footnote, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
            .padding(16)
        }
    }

    private var mockNote: String {
        var parts: [String] = []
        if !store.ads.isLive { parts.append("Rewarded ads: \(store.ads.label)") }
        if !store.purchases.isLive { parts.append("Purchases: \(store.purchases.label) (nothing is charged)") }
        return parts.joined(separator: " · ")
    }

    private func orderedSections() -> [String] {
        var seen: [String] = []
        for item in store.config.storeItems where !seen.contains(item.section) { seen.append(item.section) }
        return seen
    }
}

struct BoostRow: View {
    @EnvironmentObject var store: GameStore
    let boost: BoostConfig

    var body: some View {
        let now = store.now
        let remaining = store.sim.remainingSeconds(ofBoost: boost.id, store.state, now: now)
        let check = store.sim.canClaimBoost(boost.id, store.state, now: now)
        let isAd = boost.source == .rewardedAd
        HStack(spacing: 12) {
            SymbolTile(symbol: boost.kind == .profit ? "flame.fill" : "hare.fill",
                       colorHex: boost.kind == .profit ? "#D67826" : "#3E5C76", size: 50)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("\(boost.name) \(NumberFormatting.multiplier(boost.factor))").font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                    if isAd && !store.ads.isLive && !store.state.purchases.removeAds { Pill(text: store.ads.label, tint: .red) }
                }
                Text(boost.description).font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                Text(detail(remaining: remaining)).font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 4)
            Button { Task { await store.claimBoost(boost.id) } } label: {
                if isAd {
                    Label(store.state.purchases.removeAds ? "Claim" : "Watch", systemImage: store.state.purchases.removeAds ? "bolt.fill" : "play.fill")
                } else {
                    HStack(spacing: 4) { GoldenBoneIcon(size: 16); Text(BigNumber.format(boost.costGoldenBones ?? 0)) }
                }
            }
            .buttonStyle(ChunkyButtonStyle(tint: Theme.bone, enabled: check == .ok && (!isAd || store.adsAvailable)))
            .disabled(check != .ok || (isAd && !store.adsAvailable))
            .fixedSize()
        }
        .gameCard(padding: 12)
    }

    private func detail(remaining: Double) -> String {
        var parts = ["+\(NumberFormatting.duration(boost.durationSeconds)) each", "max \(NumberFormatting.duration(boost.maxStackSeconds))"]
        if remaining > 0 { parts.insert("\(NumberFormatting.duration(remaining)) left", at: 0) }
        if let limit = boost.dailyLimit {
            parts.append("\(limit - store.sim.claimsInLastDay(boost.id, store.state, now: store.now))/\(limit) today")
        }
        if boost.source == .rewardedAd && !store.adsAvailable { parts.append("ads unavailable") }
        return parts.joined(separator: " · ")
    }
}

struct StoreItemRow: View {
    @EnvironmentObject var store: GameStore
    let item: StoreItemConfig

    var body: some View {
        let check = store.sim.canPurchase(item.id, store.state, now: store.now)
        let owned = item.oneTime && store.state.purchases.ownedItems.contains(item.id)
        let adBlocked = item.source == .rewardedAd && !store.adsAvailable
        HStack(spacing: 12) {
            SymbolTile(symbol: item.symbol, colorHex: tileColor, size: 50)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name).font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                    if let mock = mockLabel { Pill(text: mock, tint: .red) }
                }
                Text(item.description).font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if let limit = item.dailyLimit {
                    Text("\(limit - store.sim.claimsInLastDay(item.id, store.state, now: store.now))/\(limit) left today")
                        .font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.inkSoft)
                }
            }
            Spacer(minLength: 4)
            if owned {
                Label("Owned", systemImage: "checkmark.seal.fill").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.leaf)
            } else {
                Button { Task { await store.buyStoreItem(item.id) } } label: { buttonLabel }
                    .buttonStyle(ChunkyButtonStyle(tint: item.source == .iap ? Theme.leaf : Theme.bone, enabled: check == .ok && !adBlocked))
                    .disabled(check != .ok || adBlocked)
                    .fixedSize()
            }
        }
        .gameCard(padding: 12)
    }

    @ViewBuilder private var buttonLabel: some View {
        switch item.source {
        case .iap: Text(item.displayPrice ?? "Buy")
        case .goldenBones: HStack(spacing: 4) { GoldenBoneIcon(size: 16); Text(BigNumber.format(item.costGoldenBones ?? 0)) }
        case .rewardedAd: Label(store.state.purchases.removeAds ? "Claim" : "Watch", systemImage: store.state.purchases.removeAds ? "bolt.fill" : "play.fill")
        }
    }

    private var mockLabel: String? {
        switch item.source {
        case .iap: return store.purchases.isLive ? nil : store.purchases.label
        case .rewardedAd: return store.ads.isLive || store.state.purchases.removeAds ? nil : store.ads.label
        case .goldenBones: return nil
        }
    }

    private var tileColor: String {
        switch item.section {
        case "Time Warps": return "#3E5C76"
        case "Golden Bones": return "#D6A234"
        default: return "#D67826"
        }
    }
}

/// Achievements and their Golden Bone rewards.
struct AchievementsSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let s = store.state
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(store.config.achievements) { a in
                        let unlocked = s.achievementsUnlocked.contains(a.id)
                        let claimed = s.achievementsClaimed.contains(a.id)
                        let current = store.sim.currentValue(a.condition, s)
                        let target = a.condition.kind == .territoryUnlocked ? 1 : a.condition.value
                        HStack(spacing: 12) {
                            Image(systemName: unlocked ? "trophy.fill" : "trophy")
                                .font(.title2).foregroundStyle(unlocked ? Theme.bone : Theme.inkSoft.opacity(0.5))
                                .frame(width: 40)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(a.name).font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                                Text(a.description).font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                                if !unlocked {
                                    GameProgressBar(value: min(1, current / max(1, target)), tint: Theme.bone, height: 6)
                                }
                            }
                            Spacer(minLength: 4)
                            if claimed {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.leaf).font(.title3)
                            } else {
                                Button { store.claimAchievement(a.id) } label: {
                                    HStack(spacing: 4) { GoldenBoneIcon(size: 14); Text("+\(BigNumber.format(a.rewardGoldenBones))") }
                                }
                                .buttonStyle(ChunkyButtonStyle(tint: Theme.bone, enabled: unlocked))
                                .disabled(!unlocked)
                                .fixedSize()
                            }
                        }
                        .gameCard(tint: unlocked && !claimed ? Theme.bone : nil, padding: 12)
                    }
                }
                .padding(16)
            }
            .background(GameBackground())
            .navigationTitle("Achievements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// "While you were away…" summary with the optional rewarded-ad doubling.
struct WelcomeBackSheet: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        let report = store.state.pendingOffline
        let total = report?.total ?? 0
        let removeAds = store.state.purchases.removeAds
        let mult = store.config.offline.adMultiplier
        VStack(spacing: 14) {
            HStack(alignment: .bottom, spacing: -8) {
                DogSpriteView(dog: .diesel, pose: .greet, height: 90)
                if store.state.managers["yeti"]?.recruited == true {
                    DogSpriteView(dog: .yeti, pose: .greet, height: 70, facingLeft: true)
                }
            }
            Text("While you were away…").font(.game(.title2, weight: .heavy)).foregroundStyle(Theme.ink)
            if let report {
                Text("Your dogs kept the empire running for \(NumberFormatting.duration(report.creditedSeconds)).")
                    .font(.game(.subheadline)).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    BoneIcon(size: 34)
                    Text("+\(BigNumber.format(removeAds ? total * mult : total))")
                        .font(.game(.largeTitle, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.ink)
                }
                if report.earnings.count > 1 {
                    ForEach(store.config.territories.filter { (report.earnings[$0.id] ?? 0) > 0 }) { t in
                        Text("\(t.name): +\(BigNumber.format(report.earnings[t.id] ?? 0))")
                            .font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                    }
                }
                if report.awaySeconds > report.creditedSeconds + 1 {
                    Text("Away \(NumberFormatting.duration(report.awaySeconds)); dogs work up to \(NumberFormatting.duration(report.capSeconds)) at a time. Recruit and train dogs for longer shifts.")
                        .font(.game(.caption)).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                }
                if total == 0 {
                    Text("Tip: only automated businesses earn while you're away. Assign a dog or hire a Pup Crew!")
                        .font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.diesel).multilineTextAlignment(.center)
                }
            }
            VStack(spacing: 10) {
                if removeAds {
                    Button("Collect (\(NumberFormatting.multiplier(mult)) included)") { Task { await store.claimOffline(doubled: false) } }
                        .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: true))
                } else {
                    if store.ads.isAvailable && total > 0 {
                        Button {
                            Task { await store.claimOffline(doubled: true) }
                        } label: {
                            HStack {
                                Image(systemName: "play.fill")
                                Text("Watch ad: collect \(NumberFormatting.multiplier(mult))")
                                if !store.ads.isLive { Pill(text: store.ads.label, tint: .red) }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(ChunkyButtonStyle(tint: Theme.bone, enabled: true))
                    }
                    Button("Collect") { Task { await store.claimOffline(doubled: false) } }
                        .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: true))
                }
            }
        }
        .padding(24)
        .presentationDetents([.medium, .large])
        .background(GameBackground())
    }
}
