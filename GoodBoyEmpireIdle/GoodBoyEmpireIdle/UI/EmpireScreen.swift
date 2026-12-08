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
                            BusinessRow(business: b, ref: ref, onManager: { managerSheet = ref })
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
            ManagerSheet(ref: ref).presentationDetents([.medium, .large])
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
    let onManager: () -> Void

    var body: some View {
        let s = store.state
        let sim = store.sim
        let now = store.now
        let bs = sim.businessState(ref, s)
        let automated = sim.isAutomated(ref, s)
        let cycle = sim.cycleSeconds(ref, s, now: now)
        let revenue = sim.revenuePerCycle(ref, s, now: now)
        let fast = cycle < 0.25
        let preview = sim.preview(ref, amount: store.buyAmount, s, now: now)
        let focused = sim.currentTutorialStep(s)?.focusBusiness == business.id
        let tint = Color(hex: business.colorHex)

        HStack(alignment: .top, spacing: 12) {
            // Icon = the "run" button for manual businesses.
            Button { store.tap(ref) } label: {
                SymbolTile(symbol: business.symbol, colorHex: business.colorHex, size: 64)
                    .overlay(alignment: .bottom) {
                        Text("Lv \(bs.level)")
                            .font(.game(.caption2, weight: .heavy)).monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Capsule().fill(Theme.ink.opacity(0.75)))
                            .offset(y: 7)
                    }
                    .overlay {
                        if !automated && !bs.running {
                            RoundedRectangle(cornerRadius: 17, style: .continuous)
                                .strokeBorder(Color.white, lineWidth: 3)
                                .shadow(color: tint, radius: focused ? 8 : 3)
                        }
                    }
                    .scaleEffect(!automated && !bs.running && focused ? 1.06 : 1)
                    .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: focused && !bs.running)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(automated ? "\(business.name), running automatically" : "Run \(business.name)")
            .overlay(alignment: .top) { CoinPopView(pop: store.pops[business.id]) }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(business.name)
                        .font(.game(.headline, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 4)
                    ManagerBadge(ref: ref, focused: focused && !automated, action: onManager)
                }

                // Production progress
                ZStack {
                    GameProgressBar(value: fast ? 1 : bs.progress, tint: tint, height: 24)
                        .animation(.linear(duration: GameStore.tickSeconds), value: bs.progress)
                    HStack {
                        Text(fast ? "+\(BigNumber.rate(revenue / cycle))/sec" : "+\(BigNumber.format(revenue))")
                            .font(.game(.subheadline, weight: .heavy)).monospacedDigit()
                        Spacer()
                        Text(statusText(bs: bs, automated: automated, cycle: cycle))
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

    private func statusText(bs: BusinessState, automated: Bool, cycle: Double) -> String {
        if automated || bs.running {
            return NumberFormatting.duration(max(0, (1 - bs.progress) * cycle))
        }
        return "Tap to run"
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

/// Manager slot: assigned dog's face, Pup Crew icon, or an empty "+" slot.
struct ManagerBadge: View {
    @EnvironmentObject var store: GameStore
    let ref: BusinessRef
    let focused: Bool
    let action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            Group {
                if let am = store.sim.assignedManager(ref, store.state) {
                    DogAvatar(manager: am.config, size: 36)
                        .overlay(alignment: .bottomTrailing) { abilityDot(am) }
                } else if store.sim.businessState(ref, store.state).crewHired {
                    Circle().fill(Theme.leaf.opacity(0.2)).frame(width: 36, height: 36)
                        .overlay(Image(systemName: "pawprint.2.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.leaf))
                        .overlay(Circle().strokeBorder(Theme.leaf, lineWidth: 2))
                } else {
                    Circle().strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        .foregroundStyle(focused ? Theme.diesel : Theme.inkSoft.opacity(0.6))
                        .frame(width: 36, height: 36)
                        .overlay(Image(systemName: "plus").font(.system(size: 14, weight: .heavy)).foregroundStyle(focused ? Theme.diesel : Theme.inkSoft))
                        .scaleEffect(focused && pulse ? 1.15 : 1)
                        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true } }
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Manager")
    }

    @ViewBuilder private func abilityDot(_ am: AssignedManager) -> some View {
        if store.sim.abilityReady(am.config.id, store.state, now: store.now) {
            Circle().fill(Theme.bone).frame(width: 12, height: 12)
                .overlay(Image(systemName: "bolt.fill").font(.system(size: 7, weight: .heavy)).foregroundStyle(.white))
        }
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
        let dog = DogID(rawValue: step.speaker)
        HStack(alignment: .bottom, spacing: 10) {
            DogSpriteView(dog: dog, pose: .happy, height: 64)
                .frame(width: 60)
            VStack(alignment: .leading, spacing: 8) {
                Text(step.text)
                    .font(.game(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    if let focus = step.focusTab, let t = GameTab(rawValue: focus) {
                        Button("Go to \(t.title)") { tab = t }
                            .buttonStyle(ChunkyButtonStyle(tint: Theme.color(for: dog), enabled: true))
                    }
                    if step.completion.kind == .never {
                        Button("Got it!") { store.dismissTutorialStep() }
                            .buttonStyle(ChunkyButtonStyle(tint: Theme.color(for: dog), enabled: true))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .gameCard(tint: Theme.color(for: dog), padding: 12)
        .transition(.scale.combined(with: .opacity))
    }
}

// MARK: - Manager assignment sheet

struct ManagerSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    let ref: BusinessRef

    var body: some View {
        let s = store.state
        let sim = store.sim
        let b = sim.businessConfig(ref)!
        let current = sim.assignedManager(ref, s)
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    SectionTitle(title: "Who runs \(b.name)?",
                                 subtitle: "Assigned dogs run the business automatically and add their bonuses. Specialists earn double bonuses.")
                    ForEach(store.config.managers.filter { s.managers[$0.id]?.recruited == true }) { m in
                        let ms = s.managers[m.id]!
                        let stats = sim.effectiveStats(m, level: ms.level, at: b)
                        let here = current?.config.id == m.id
                        HStack(spacing: 12) {
                            DogAvatar(manager: m, size: 52)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text("\(m.name) · Lv \(ms.level)").font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                                    if sim.isSpecialist(m, for: b) { Pill(text: "Specialist", tint: Theme.leaf) }
                                }
                                Text(stats.summary(includeOffline: false)).font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                                if let a = ms.assignment, a != ref, let other = sim.businessConfig(a) {
                                    Text("Currently running \(other.name)").font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                                }
                            }
                            Spacer(minLength: 0)
                            Button(here ? "Bench" : "Assign") {
                                store.assign(m.id, to: here ? nil : ref)
                                if !here { dismiss() }
                            }
                            .buttonStyle(ChunkyButtonStyle(tint: here ? Theme.inkSoft : Theme.diesel, enabled: true))
                        }
                        .gameCard(tint: here ? Theme.diesel : nil, padding: 12)
                    }

                    let crewHired = sim.businessState(ref, s).crewHired
                    HStack(spacing: 12) {
                        Circle().fill(Theme.leaf.opacity(0.2)).frame(width: 52, height: 52)
                            .overlay(Image(systemName: "pawprint.2.fill").font(.title3.bold()).foregroundStyle(Theme.leaf))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.config.pupCrew.name).font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                            Text(store.config.pupCrew.description).font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                        }
                        Spacer(minLength: 0)
                        if crewHired {
                            Label("Hired", systemImage: "checkmark.circle.fill").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.leaf)
                        } else {
                            PriceButton(title: "Hire", cost: sim.crewCost(ref), affordable: sim.coins(ref.territoryID, s) >= sim.crewCost(ref), tint: Theme.leaf) {
                                store.hireCrew(ref)
                            }
                            .fixedSize()
                        }
                    }
                    .gameCard(padding: 12)

                    let locked = store.config.managers.filter { s.managers[$0.id]?.recruited != true }
                    if !locked.isEmpty {
                        Text("More dogs can be recruited on the Dogs tab.")
                            .font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                    }
                }
                .padding(16)
            }
            .background(GameBackground())
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
