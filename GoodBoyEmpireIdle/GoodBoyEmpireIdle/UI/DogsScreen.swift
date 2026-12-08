import SwiftUI
import IdleEngine

/// The pack: every dog is a manager who boosts the businesses they manage.
/// Your own dog first, then story dogs you unlock by playing, then breeds
/// bought with Golden Bones, then store exclusives.
struct DogsScreen: View {
    @EnvironmentObject var store: GameStore
    @State private var editingStarter = false

    var body: some View {
        let s = store.state
        let sim = store.sim
        let all = store.config.managers
        let pack = all.filter { sim.isRecruited($0.id, s) }
        let story = all.filter { $0.kind == .story && !sim.isRecruited($0.id, s) }
        let premium = all.filter { $0.kind == .premium && !sim.isRecruited($0.id, s) }
        let exclusive = all.filter { $0.kind == .exclusive && !sim.isRecruited($0.id, s) }

        ScrollView {
            VStack(spacing: 12) {
                if store.kennelEnabled {
                    KennelSection()
                } else {
                    SectionTitle(title: "Your Pack · \(pack.count)",
                                 subtitle: "Every business runs on its own. Each dog manages a group of businesses and boosts them. Train dogs to boost more. Dogs stay when you \(store.config.currency.prestigeAction.lowercased()).")
                    ForEach(pack) { m in DogCard(manager: m, onRename: { editingStarter = true }) }
                }

                if !story.isEmpty {
                    SectionTitle(title: "Join as you grow", subtitle: "Good Boy Empire regulars. They show up as your empire grows.")
                    ForEach(story) { m in DogCard(manager: m) }
                }
                if !premium.isEmpty {
                    SectionTitle(title: "Golden Bone breeds", subtitle: "Recruit with \(store.config.currency.premium). Earn them from achievements or the store.")
                    ForEach(premium) { m in DogCard(manager: m) }
                }
                if !exclusive.isEmpty {
                    SectionTitle(title: "Store exclusives", subtitle: "Designer and fan-favorite breeds, only in the store.")
                    ForEach(exclusive) { m in DogCard(manager: m) }
                }
            }
            .padding(16)
        }
        .sheet(isPresented: $editingStarter) { StarterPickerView(isEditing: true) }
    }
}

struct DogCard: View {
    @EnvironmentObject var store: GameStore
    let manager: ManagerConfig
    var onRename: (() -> Void)? = nil
    /// false inside a dog's profile, which already shows the dog.
    var showsHeader = true

    var body: some View {
        let s = store.state
        let sim = store.sim
        let ms = s.managers[manager.id] ?? ManagerState()
        let revealed = sim.isRevealed(manager, s)
        let tint = store.tint(for: manager.id)

        VStack(alignment: .leading, spacing: 10) {
            if showsHeader { header(ms: ms, revealed: revealed, tint: tint) }
            if !revealed {
                if let c = manager.revealCondition {
                    Label(ConditionText.describe(c, config: store.config), systemImage: "lock.fill")
                        .font(.game(.footnote, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                }
            } else {
                managesBlock(level: ms.recruited ? ms.level : 1)
                if ms.recruited {
                    abilityRow(ms)
                    levelRow(ms)
                } else {
                    recruitRow()
                }
            }
        }
        .gameCard(tint: ms.recruited ? tint : nil)
    }

    private func header(ms: ManagerState, revealed: Bool, tint: Color) -> some View {
        let s = store.state
        let sim = store.sim
        return HStack(alignment: .top, spacing: 12) {
            PackDogView(managerID: manager.id, pose: ms.recruited ? .happy : .sit, height: 76)
                .frame(width: 76)
                .saturation(revealed ? (ms.recruited ? 1 : 0.6) : 0)
                .opacity(revealed ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(revealed ? store.dogName(manager.id) : "???")
                        .font(.game(.title3, weight: .heavy)).foregroundStyle(Theme.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    RarityBadge(rarity: manager.rarity)
                }
                if let breed = sim.breedName(manager, s), revealed {
                    Text(breed).font(.game(.caption, weight: .heavy)).foregroundStyle(tint)
                }
                Text(manager.title).font(.game(.caption, weight: .bold)).foregroundStyle(Theme.inkSoft)
                if revealed {
                    Text(manager.personality).font(.game(.footnote)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if manager.portrait.provisional && revealed {
                    Pill(text: "Art pending", tint: Theme.inkSoft)
                }
            }
            Spacer(minLength: 0)
            if manager.kind == .starter, let onRename {
                Button(action: onRename) {
                    Image(systemName: "pencil.circle.fill").font(.title2).foregroundStyle(Theme.inkSoft)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rename or change breed")
            }
        }
    }

    private func managesBlock(level: Int) -> some View {
        let stats = store.sim.managerStats(manager, level: level)
        let count = store.sim.managedBusinesses(manager).count
        return VStack(alignment: .leading, spacing: 6) {
            Text(stats.summary()).font(.game(.footnote, weight: .bold)).foregroundStyle(Theme.ink)
            HStack(spacing: 4) {
                Text("Manages:").font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.inkSoft)
                if manager.managesEverything {
                    Pill(text: "every business", tint: Theme.bone)
                } else {
                    ForEach(manager.manages, id: \.self) { tag in
                        Pill(text: tag, tint: Theme.leaf.opacity(0.85))
                    }
                }
            }
            Text(manager.managesEverything ? "Boosts all \(count) businesses in every territory."
                                           : "Boosts \(count) businesses across all territories.")
                .font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
        }
    }

    @ViewBuilder private func recruitRow() -> some View {
        let s = store.state
        switch manager.kind {
        case .exclusive:
            let item = manager.storeItemID.flatMap { store.config.storeItem($0) }
            HStack {
                if !store.purchases.isLive { Pill(text: store.purchases.label, tint: .red) }
                Text("Store exclusive").font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                Spacer()
                Button(item?.displayPrice ?? "Buy") { store.recruit(manager.id) }
                    .buttonStyle(ChunkyButtonStyle(tint: Theme.bone, enabled: item != nil))
                    .fixedSize()
            }
        case .premium:
            let cost = manager.recruitCostGoldenBones
            HStack {
                Text("Wants to join your pack.").font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                Spacer()
                Button { store.recruit(manager.id) } label: {
                    HStack(spacing: 4) { GoldenBoneIcon(size: 16); Text(BigNumber.format(cost)).monospacedDigit() }
                }
                .buttonStyle(ChunkyButtonStyle(tint: Theme.bone, enabled: s.goldenBones >= cost))
                .fixedSize()
            }
        default:
            HStack {
                Text("Wants to join your pack.").font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                Spacer()
                PriceButton(title: "Recruit", cost: manager.recruitCostCoins,
                            affordable: store.coins >= manager.recruitCostCoins && s.goldenBones >= manager.recruitCostGoldenBones,
                            tint: store.tint(for: manager.id)) {
                    store.recruit(manager.id)
                }
                .fixedSize()
            }
        }
    }

    private func abilityRow(_ ms: ManagerState) -> some View {
        let now = store.now
        let active = (ms.abilityActiveUntil ?? .distantPast) > now
        let ready = store.sim.abilityReady(manager.id, store.state, now: now)
        let status: String
        if active {
            status = "Active · \(NumberFormatting.duration(ms.abilityActiveUntil!.timeIntervalSince(now)))"
        } else if ready {
            status = "Ready!"
        } else {
            status = "Recharging · \(NumberFormatting.duration((ms.abilityReadyAt ?? now).timeIntervalSince(now)))"
        }
        return HStack(spacing: 10) {
            Image(systemName: "bolt.fill").foregroundStyle(Theme.bone)
            VStack(alignment: .leading, spacing: 1) {
                Text(manager.ability.name).font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                Text(manager.ability.description).font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button(active ? "Active" : (ready ? "Use" : status)) { store.activateAbility(manager.id) }
                .buttonStyle(ChunkyButtonStyle(tint: Theme.bone, enabled: ready))
                .disabled(!ready)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.bone.opacity(0.12)))
        .accessibilityElement(children: .combine)
        .accessibilityValue(status)
    }

    private func levelRow(_ ms: ManagerState) -> some View {
        let maxed = ms.level >= manager.maxLevel
        let cost = store.sim.levelUpCost(manager, currentLevel: ms.level)
        let next = store.sim.managerStats(manager, level: ms.level + 1)
        return HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Level \(ms.level) / \(manager.maxLevel)").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                if !maxed {
                    Text("Next: \(next.summary())").font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            if maxed {
                Pill(text: "Max", tint: Theme.bone)
            } else {
                PriceButton(title: "Train", cost: cost, affordable: store.coins >= cost,
                            tint: store.tint(for: manager.id)) {
                    store.levelUp(manager.id)
                }
                .fixedSize()
            }
        }
    }
}

/// Territories: switch between them and open new ones.
struct MapScreen: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        let s = store.state
        let sim = store.sim
        ScrollView {
            VStack(spacing: 12) {
                SectionTitle(title: "The Empire Map",
                             subtitle: "Every open territory keeps earning on its own, even while you're somewhere else. Each has its own \(store.config.currency.primary).")
                ForEach(store.config.territories) { t in
                    let ts = s.territories[t.id]
                    let unlocked = ts?.unlocked == true
                    let revealed = sim.isRevealed(territory: t, s)
                    let active = s.activeTerritoryID == t.id
                    let tint = Color(hex: t.themeColorHex)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: unlocked ? "flag.fill" : "lock.fill").foregroundStyle(tint)
                            Text(revealed ? t.name : "Uncharted Territory").font(.game(.title3, weight: .heavy)).foregroundStyle(Theme.ink)
                            Spacer()
                            if active { Pill(text: "You are here", tint: tint) }
                            if t.incomeMultiplier != 1 && revealed { Pill(text: "\(NumberFormatting.multiplier(t.incomeMultiplier)) income", tint: Theme.bone) }
                        }
                        if revealed {
                            Text(t.subtitle).font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                        }
                        if unlocked {
                            HStack {
                                BoneIcon(size: 18)
                                Text(BigNumber.format(ts?.coins ?? 0)).font(.game(.headline, weight: .heavy)).monospacedDigit()
                                Text("· \(BigNumber.rate(sim.territoryIncomePerSecond(t.id, s, now: store.now)))/sec")
                                    .font(.game(.footnote, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                                Spacer()
                                if !active {
                                    Button("Go") { store.switchTerritory(t.id) }
                                        .buttonStyle(ChunkyButtonStyle(tint: tint, enabled: true))
                                }
                            }
                        } else if revealed, let u = t.unlock {
                            if let c = u.condition {
                                Label(ConditionText.describe(c, config: store.config),
                                      systemImage: sim.evaluate(c, s) ? "checkmark.circle.fill" : "circle")
                                    .font(.game(.footnote, weight: .semibold))
                                    .foregroundStyle(sim.evaluate(c, s) ? Theme.leaf : Theme.inkSoft)
                            }
                            HStack {
                                Text("Paid with \(store.config.territory(u.payFromTerritory)?.name ?? "") \(store.config.currency.primary)")
                                    .font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                                Spacer()
                                PriceButton(title: "Open", cost: u.costCoins, affordable: sim.canUnlock(territory: t.id, s) == .ok, tint: tint) {
                                    store.unlockTerritory(t.id)
                                }
                                .fixedSize()
                            }
                        } else if let c = t.revealCondition {
                            Label(ConditionText.describe(c, config: store.config), systemImage: "binoculars.fill")
                                .font(.game(.footnote, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                    .gameCard(tint: active ? tint : nil)
                    .opacity(revealed ? 1 : 0.7)
                }
            }
            .padding(16)
        }
    }
}
