import SwiftUI
import IdleEngine

/// The main gameplay screen: boosts, contextual guide, buy-amount selector and
/// the vertical list of businesses in the active territory.
struct EmpireScreen: View {
    @EnvironmentObject var store: GameStore
    @Binding var tab: GameTab
    @State private var managerSheet: BusinessRef?

    var body: some View {
        let s = store.state
        let territory = store.activeTerritory
        let firstUnowned = territory.businesses.firstIndex { store.sim.level(store.ref($0), s) == 0 }

        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    BoostBar(tab: $tab)
                    if let step = store.sim.currentTutorialStep(s) {
                        TutorialCard(step: step, tab: $tab)
                    }
                    BuyAmountPicker()
                    ForEach(Array(territory.businesses.enumerated()), id: \.element.id) { index, b in
                        let ref = store.ref(b)
                        if store.sim.level(ref, s) > 0 {
                            BusinessRow(business: b, ref: ref, onDogs: { managerSheet = ref })
                                .id(b.id)
                        } else if index == firstUnowned {
                            NewBusinessRow(business: b, ref: ref).id(b.id)
                        } else if let first = firstUnowned, index == first + 1 {
                            LockedCard(hint: "Open \(territory.businesses[first].name) to discover the next business")
                        }
                    }
                    GlobalMilestoneCard()
                    Color.clear.frame(height: 8)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .onChange(of: store.state.tutorialStep) { _, _ in
                if let focus = store.sim.currentTutorialStep(store.state)?.focusBusiness {
                    withAnimation { proxy.scrollTo(focus, anchor: .center) }
                }
            }
        }
        .sheet(item: $managerSheet) { ref in
            BusinessDogsSheet(ref: ref, tab: $tab).presentationDetents([.medium, .large])
        }
    }
}

extension BusinessRef: Identifiable {
    public var id: String { territoryID + "/" + businessID }
}

// MARK: - Business row

struct BusinessRow: View {
    @EnvironmentObject var store: GameStore
    let business: BusinessConfig
    let ref: BusinessRef
    let onDogs: () -> Void

    var body: some View {
        let s = store.state
        let sim = store.sim
        let now = store.now
        let bs = sim.businessState(ref, s)
        let cycle = sim.cycleSeconds(ref, s, now: now)
        let revenue = sim.revenuePerCycle(ref, s, now: now)
        let fast = cycle < 0.25
        let preview = sim.preview(ref, amount: store.buyAmount, s, now: now)
        let focused = sim.currentTutorialStep(s)?.focusBusiness == business.id
        let tint = Color(hex: business.colorHex)

        HStack(alignment: .top, spacing: 12) {
            SymbolTile(symbol: business.symbol, colorHex: business.colorHex, size: 64)
                .overlay(alignment: .bottom) {
                    Text("Lv \(bs.level)")
                        .font(.game(.caption2, weight: .heavy)).monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(Theme.ink.opacity(0.75)))
                        .offset(y: 7)
                }
                .overlay(alignment: .top) { CoinPopView(pop: store.pops[business.id]) }
                .accessibilityLabel("\(business.name), level \(bs.level)")

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center) {
                    Text(business.name)
                        .font(.game(.headline, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 4)
                    ManagingDogsButton(ref: ref, action: onDogs)
                }

                // Production progress (always running)
                ZStack {
                    GameProgressBar(value: fast ? 1 : bs.progress, tint: tint, height: 24)
                        .animation(.linear(duration: GameStore.tickSeconds), value: bs.progress)
                    HStack {
                        Text(fast ? "+\(BigNumber.rate(revenue / cycle))/sec" : "+\(BigNumber.format(revenue))")
                            .font(.game(.subheadline, weight: .heavy)).monospacedDigit()
                        Spacer()
                        Text(fast ? "" : NumberFormatting.duration(max(0, (1 - bs.progress) * cycle)))
                            .font(.game(.caption, weight: .bold)).monospacedDigit()
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                    .padding(.horizontal, 8)
                }

                HStack(spacing: 8) {
                    MilestoneProgress(business: business, level: bs.level)
                    PriceButton(title: store.buyAmount == .max ? "x\(preview.quantity)" : store.buyAmount.label,
                                cost: preview.cost, affordable: preview.affordable, tint: tint) {
                        store.buy(ref)
                    }
                    .fixedSize()
                }
            }
        }
        .gameCard(tint: focused ? Theme.diesel : nil, padding: 12)
    }
}

/// Floating "+X" when a business pays out.
struct CoinPopView: View {
    let pop: CoinPop?

    var body: some View {
        ZStack {
            if let pop { RisingText(amount: pop.amount).id(pop.id) }
        }
        .allowsHitTesting(false)
        .fixedSize()
    }

    /// New identity per pop, so every payout gets its own fresh animation.
    private struct RisingText: View {
        let amount: Double
        @State private var rise = false

        var body: some View {
            Text("+\(BigNumber.format(amount))")
                .font(.game(.caption, weight: .heavy)).monospacedDigit()
                .foregroundStyle(Theme.bone)
                .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                .offset(y: rise ? -26 : 0)
                .opacity(rise ? 0 : 1)
                .onAppear { withAnimation(.easeOut(duration: 0.9)) { rise = true } }
        }
    }
}

/// "Next: Lv 25 · Speed x2" with a mini progress bar.
struct MilestoneProgress: View {
    @EnvironmentObject var store: GameStore
    let business: BusinessConfig
    let level: Int

    var body: some View {
        if let next = store.sim.nextMilestone(business, level: level) {
            let prev = store.sim.previousMilestoneLevel(business, level: level)
            let progress = Double(level - prev) / Double(max(1, next.level - prev))
            VStack(alignment: .leading, spacing: 3) {
                Text("Lv \(next.level): \(next.kind == .profit ? "Profit" : "Speed") \(NumberFormatting.multiplier(next.factor))")
                    .font(.game(.caption2, weight: .bold))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1).minimumScaleFactor(0.7)
                GameProgressBar(value: progress, tint: Theme.bone, height: 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("All milestones!").font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.bone)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The faces of the dogs boosting this business; tap for details.
struct ManagingDogsButton: View {
    @EnvironmentObject var store: GameStore
    let ref: BusinessRef
    let action: () -> Void

    var body: some View {
        let dogs = store.sim.managers(of: ref, store.state)
        let boost = store.sim.managedStats(ref, store.state)
        Button(action: action) {
            HStack(spacing: 4) {
                DogStack(managers: dogs, size: 28)
                if boost.profit > 0 {
                    Text("+\(BigNumber.percent(boost.profit))")
                        .font(.game(.caption2, weight: .heavy)).monospacedDigit()
                        .foregroundStyle(Theme.leaf)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dogs managing this business: \(dogs.map { store.dogName($0.id) }.joined(separator: ", "))")
    }
}

/// The next business you can open.
struct NewBusinessRow: View {
    @EnvironmentObject var store: GameStore
    let business: BusinessConfig
    let ref: BusinessRef

    var body: some View {
        let s = store.state
        let cost = store.sim.upgradeCost(ref, quantity: 1, s, now: store.now)
        let unlocked = store.sim.isBusinessUnlocked(ref, s)
        let affordable = unlocked && cost <= store.coins
        HStack(spacing: 12) {
            SymbolTile(symbol: business.symbol, colorHex: business.colorHex, size: 64)
                .saturation(affordable ? 1 : 0.2)
            VStack(alignment: .leading, spacing: 4) {
                Text(business.name).font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                Text(business.tagline).font(.game(.caption)).foregroundStyle(Theme.inkSoft).lineLimit(2)
                if let c = business.unlockCondition, !unlocked {
                    Label(ConditionText.describe(c, config: store.config), systemImage: "lock.fill")
                        .font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.inkSoft)
                } else {
                    GameProgressBar(value: min(1, store.coins / max(1, cost)), tint: Theme.bone, height: 6)
                }
            }
            Spacer(minLength: 0)
            Button {
                let saved = store.buyAmount
                store.buyAmount = .count(1)
                store.buy(ref)
                store.buyAmount = saved
            } label: {
                VStack(spacing: 2) {
                    Text("Open").font(.game(.caption, weight: .heavy))
                    HStack(spacing: 4) { BoneIcon(size: 14); Text(BigNumber.format(cost)).monospacedDigit() }
                }
            }
            .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: affordable))
            .disabled(!affordable)
        }
        .gameCard(tint: affordable ? Theme.leaf : nil, padding: 12)
    }
}

struct BuyAmountPicker: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        HStack(spacing: 6) {
            Text("Buy").font(.game(.caption, weight: .heavy)).foregroundStyle(Theme.inkSoft)
            ForEach(store.buyOptions, id: \.self) { option in
                Button { store.buyAmount = option } label: {
                    Text(option.label)
                        .font(.game(.caption, weight: .heavy))
                        .foregroundStyle(store.buyAmount == option ? .white : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(Capsule().fill(store.buyAmount == option ? Theme.diesel : Theme.card))
                        .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// "Every business at Lv 25: Profit x2" for the territory.
struct GlobalMilestoneCard: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        let tid = store.state.activeTerritoryID
        if let next = store.sim.nextGlobalMilestone(tid, store.state) {
            let low = store.sim.lowestLevel(in: tid, store.state)
            VStack(alignment: .leading, spacing: 6) {
                Label("Empire milestone", systemImage: "crown.fill")
                    .font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.bone)
                Text("Get every business here to level \(next.allBusinessesLevel) for \(NumberFormatting.multiplier(next.profitFactor)) profit on all of them.")
                    .font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                GameProgressBar(value: Double(low) / Double(next.allBusinessesLevel), tint: Theme.bone, height: 8)
            }
            .gameCard()
        }
    }
}

// MARK: - Boosts

struct BoostBar: View {
    @EnvironmentObject var store: GameStore
    @Binding var tab: GameTab

    var body: some View {
        let now = store.now
        let active = store.sim.activeBoosts(store.state, now: now)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(active, id: \.boostID) { b in
                    let name = store.config.boost(b.boostID)?.name ?? b.boostID
                    HStack(spacing: 5) {
                        Image(systemName: b.kind == .profit ? "flame.fill" : "hare.fill")
                        Text("\(name) \(NumberFormatting.multiplier(b.factor))").font(.game(.caption, weight: .heavy))
                        Text(NumberFormatting.duration(b.expiresAt.timeIntervalSince(now))).font(.game(.caption, weight: .bold)).monospacedDigit()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(Capsule().fill(b.kind == .profit ? Theme.diesel : Theme.yeti))
                }
                if let quick = store.config.boosts.first(where: { $0.source == .rewardedAd }), store.adsAvailable {
                    Button { Task { await store.claimBoost(quick.id) } } label: {
                        HStack(spacing: 5) {
                            Image(systemName: store.state.purchases.removeAds ? "bolt.fill" : "play.rectangle.fill")
                            Text("\(quick.name) \(NumberFormatting.multiplier(quick.factor))").font(.game(.caption, weight: .heavy))
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(Capsule().fill(Theme.bone.opacity(0.25)))
                        .overlay(Capsule().strokeBorder(Theme.bone, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.sim.canClaimBoost(quick.id, store.state, now: now) != .ok)
                }
                Button { tab = .store } label: {
                    Label("Boosts", systemImage: "bolt.circle.fill").font(.game(.caption, weight: .heavy))
                        .foregroundStyle(Theme.inkSoft)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(Capsule().fill(Theme.card))
                        .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Tutorial

struct TutorialCard: View {
    @EnvironmentObject var store: GameStore
    let step: TutorialStepConfig
    @Binding var tab: GameTab

    var body: some View {
        let tint = store.tint(for: step.speaker)
        HStack(alignment: .bottom, spacing: 10) {
            PackDogView(managerID: step.speaker, pose: .happy, height: 64)
                .frame(width: 64)
            VStack(alignment: .leading, spacing: 8) {
                Text(store.tutorialText(step))
                    .font(.game(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    if let focus = step.focusTab, let t = GameTab(rawValue: focus) {
                        Button("Go to \(t.title)") { tab = t }
                            .buttonStyle(ChunkyButtonStyle(tint: tint, enabled: true))
                    }
                    if step.completion.kind == .never {
                        Button("Got it!") { store.dismissTutorialStep() }
                            .buttonStyle(ChunkyButtonStyle(tint: tint, enabled: true))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .gameCard(tint: tint, padding: 12)
        .transition(.scale.combined(with: .opacity))
    }
}

// MARK: - Who manages this business

struct BusinessDogsSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    let ref: BusinessRef
    @Binding var tab: GameTab

    var body: some View {
        let s = store.state
        let sim = store.sim
        let b = sim.businessConfig(ref)!
        let all = store.config.managers.filter { sim.manages($0, b) }
        let pack = all.filter { sim.isRecruited($0.id, s) }
        let others = all.filter { !sim.isRecruited($0.id, s) && sim.isRevealed($0, s) }
        let total = sim.managedStats(ref, s)
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    SectionTitle(title: b.name,
                                 subtitle: "Runs on its own. Every dog who manages it adds their bonus: \(total.summary(includeOffline: false)).")
                    if store.kennelEnabled { BusinessEmployeeSection(ref: ref) }
                    ForEach(pack) { m in
                        let lvl = s.managers[m.id]?.level ?? 1
                        HStack(spacing: 12) {
                            DogAvatar(manager: m, size: 52)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(store.dogName(m.id)) · Lv \(lvl)").font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                                Text(sim.managerStats(m, level: lvl).summary(includeOffline: false))
                                    .font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                            }
                            Spacer(minLength: 0)
                        }
                        .gameCard(tint: store.tint(for: m.id), padding: 12)
                    }
                    if !others.isEmpty {
                        Text("Could also manage it").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(others) { m in
                            HStack(spacing: 12) {
                                DogAvatar(manager: m, size: 44, dimmed: true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.dogName(m.id)).font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                                    Text(sim.managerStats(m, level: 1).summary(includeOffline: false))
                                        .font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                                }
                                Spacer(minLength: 0)
                            }
                            .gameCard(padding: 10)
                        }
                        Button("See them on the Kennel tab") { tab = .dogs; dismiss() }
                            .buttonStyle(ChunkyButtonStyle(tint: Theme.diesel, enabled: true))
                    }
                }
                .padding(16)
            }
            .background(GameBackground())
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
