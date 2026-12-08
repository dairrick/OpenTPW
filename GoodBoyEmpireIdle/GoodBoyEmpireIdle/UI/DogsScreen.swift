import SwiftUI
import IdleEngine

/// Recruit, level up, assign and use each dog's ability.
struct DogsScreen: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image("dogs_hero")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
                    .accessibilityLabel("Diesel and Yeti")
                SectionTitle(title: "The Pack",
                             subtitle: "Dogs run businesses automatically, add bonuses, and earn double on their specialties. They stay with you when you \(store.config.currency.prestigeAction.lowercased()).")
                ForEach(store.config.managers) { m in
                    DogCard(manager: m)
                }
            }
            .padding(16)
        }
    }
}

struct DogCard: View {
    @EnvironmentObject var store: GameStore
    let manager: ManagerConfig

    var body: some View {
        let s = store.state
        let sim = store.sim
        let ms = s.managers[manager.id] ?? ManagerState()
        let revealed = sim.isRevealed(manager, s)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                portrait(recruited: ms.recruited, revealed: revealed)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(revealed ? manager.name : "???").font(.game(.title3, weight: .heavy)).foregroundStyle(Theme.ink)
                        RarityBadge(rarity: manager.rarity)
                        if manager.portrait.provisional { Pill(text: "Art pending", tint: Theme.inkSoft) }
                    }
                    Text(manager.title).font(.game(.caption, weight: .bold)).foregroundStyle(Theme.inkSoft)
                    if revealed {
                        Text(manager.personality).font(.game(.footnote)).foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }

            if !revealed {
                if let c = manager.revealCondition {
                    Label(ConditionText.describe(c, config: store.config), systemImage: "lock.fill")
                        .font(.game(.footnote, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                }
            } else if !ms.recruited {
                statsBlock(level: 1)
                HStack {
                    Text("Wants to join your empire.").font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    PriceButton(title: "Recruit", cost: manager.recruitCostCoins,
                                affordable: store.coins >= manager.recruitCostCoins && s.goldenBones >= manager.recruitCostGoldenBones,
                                tint: Theme.color(for: DogID(rawValue: manager.id))) {
                        store.recruit(manager.id)
                    }
                    .fixedSize()
                }
            } else {
                statsBlock(level: ms.level)
                assignmentRow(ms)
                abilityRow(ms)
                levelRow(ms)
            }
        }
        .gameCard(tint: ms.recruited ? Theme.color(for: DogID(rawValue: manager.id)) : nil)
    }

    @ViewBuilder private func portrait(recruited: Bool, revealed: Bool) -> some View {
        let dog = DogID(rawValue: manager.id)
        if revealed, PoseLibrary.image(for: dog, pose: .idle) != nil {
            DogSpriteView(dog: dog, pose: recruited ? .happy : .sit, height: 84)
                .frame(width: 80)
                .saturation(recruited ? 1 : 0.3)
        } else {
            DogAvatar(manager: manager, size: 72, dimmed: !revealed)
        }
    }

    private func statsBlock(level: Int) -> some View {
        let stats = store.sim.managerStats(manager, level: level)
        return VStack(alignment: .leading, spacing: 6) {
            Text(stats.summary()).font(.game(.footnote, weight: .bold)).foregroundStyle(Theme.ink)
            HStack(spacing: 4) {
                Text("Specialties:").font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.inkSoft)
                ForEach(manager.specialtyTags, id: \.self) { tag in
                    Pill(text: tag, tint: Theme.leaf.opacity(0.85))
                }
            }
        }
    }

    private func assignmentRow(_ ms: ManagerState) -> some View {
        let s = store.state
        let current = ms.assignment.flatMap { store.sim.businessConfig($0) }
        return HStack {
            Image(systemName: current == nil ? "moon.zzz.fill" : "briefcase.fill").foregroundStyle(Theme.inkSoft)
            Text(current.map { "Running \($0.name)" } ?? "On the bench")
                .font(.game(.footnote, weight: .semibold)).foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer()
            Menu {
                ForEach(store.config.territories.filter { s.territories[$0.id]?.unlocked == true }) { t in
                    Section(t.name) {
                        ForEach(t.businesses.filter { store.sim.level(BusinessRef(territoryID: t.id, businessID: $0.id), s) > 0 }) { b in
                            let ref = BusinessRef(territoryID: t.id, businessID: b.id)
                            Button {
                                store.assign(manager.id, to: ref)
                            } label: {
                                let star = store.sim.isSpecialist(manager, for: b) ? " ★" : ""
                                Text(b.name + star)
                            }
                        }
                    }
                }
                if ms.assignment != nil {
                    Button("Send to the bench", role: .destructive) { store.assign(manager.id, to: nil) }
                }
            } label: {
                Text(current == nil ? "Assign" : "Move")
                    .font(.game(.subheadline, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(minHeight: 36)
                    .background(Capsule().fill(Theme.diesel))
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
        } else if ms.assignment == nil {
            status = "Assign to use"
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
                            tint: Theme.color(for: DogID(rawValue: manager.id))) {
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
