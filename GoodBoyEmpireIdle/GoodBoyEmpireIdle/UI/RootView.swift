import SwiftUI
import IdleEngine

enum GameTab: String, CaseIterable {
    case empire, dogs, map, treasure, store

    var title: String {
        switch self {
        case .empire: return "Empire"
        case .dogs: return "Dogs"
        case .map: return "Map"
        case .treasure: return "Treasure"
        case .store: return "Store"
        }
    }

    var icon: String {
        switch self {
        case .empire: return "building.2.fill"
        case .dogs: return "pawprint.fill"
        case .map: return "map.fill"
        case .treasure: return "shippingbox.and.arrow.backward.fill"
        case .store: return "bag.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: GameStore
    @State private var tab: GameTab = .empire
    @State private var showAchievements = false
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(showAchievements: $showAchievements, showSettings: $showSettings)
            ZStack {
                switch tab {
                case .empire: EmpireScreen(tab: $tab)
                case .dogs: DogsScreen()
                case .map: MapScreen()
                case .treasure: TreasureScreen()
                case .store: StoreScreen()
                }
            }
            .frame(maxHeight: .infinity)
            GameTabBar(tab: $tab, badges: badges)
        }
        .background(GameBackground())
        .overlay(alignment: .top) { ToastView().padding(.top, 4) }
        .overlay { if store.adInProgress { MockAdOverlay(label: store.ads.label) } }
        .overlay { if store.purchaseInProgress { ProgressView().controlSize(.large).padding(30).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20)) } }
        .sheet(isPresented: offlineBinding) { WelcomeBackSheet().interactiveDismissDisabled() }
        .sheet(isPresented: $showAchievements) { AchievementsSheet() }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .alert("Heads up", isPresented: noticeBinding) {
            Button("OK") { store.notice = nil }
        } message: { Text(store.notice ?? "") }
    }

    private var badges: [GameTab: Bool] {
        let s = store.state
        let sim = store.sim
        var b: [GameTab: Bool] = [:]
        b[.treasure] = sim.canPrestige(s)
        b[.dogs] = store.config.managers.contains { m in
            s.managers[m.id]?.recruited != true && sim.isRevealed(m, s) && store.coins >= m.recruitCostCoins
        } || sim.currentTutorialStep(s)?.focusTab == "dogs"
        b[.map] = store.config.territories.contains { sim.canUnlock(territory: $0.id, s) == .ok }
        return b
    }

    private var offlineBinding: Binding<Bool> {
        Binding(get: { store.state.pendingOffline != nil && !store.adInProgress }, set: { _ in })
    }

    private var noticeBinding: Binding<Bool> {
        Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })
    }
}

struct GameTabBar: View {
    @Binding var tab: GameTab
    let badges: [GameTab: Bool]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(GameTab.allCases, id: \.self) { t in
                Button {
                    tab = t
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon)
                            .font(.system(size: 20, weight: .bold))
                            .overlay(alignment: .topTrailing) {
                                if badges[t] == true {
                                    Circle().fill(Color.red).frame(width: 9, height: 9).offset(x: 6, y: -3)
                                }
                            }
                        Text(t.title).font(.game(.caption2, weight: .bold))
                    }
                    .foregroundStyle(tab == t ? Theme.diesel : Theme.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(.top, 6)
        .background(Theme.card.shadow(.drop(color: Theme.ink.opacity(0.12), radius: 6, y: -2)), ignoresSafeAreaEdges: .bottom)
    }
}

/// Persistent top bar: territory, balance, premium + prestige currencies, dogs.
struct HeaderView: View {
    @EnvironmentObject var store: GameStore
    @Binding var showAchievements: Bool
    @Binding var showSettings: Bool

    var body: some View {
        let s = store.state
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.activeTerritory.name.uppercased())
                        .font(.game(.caption, weight: .heavy))
                        .foregroundStyle(Color(hex: store.activeTerritory.themeColorHex))
                    ResourceDisplay(amount: store.coins, perSecond: store.incomePerSecond)
                }
                Spacer(minLength: 4)
                HeaderDogs()
            }
            HStack(spacing: 8) {
                CurrencyChip(icon: AnyView(GoldenBoneIcon(size: 16)), value: BigNumber.format(s.goldenBones))
                    .accessibilityLabel("\(BigNumber.format(s.goldenBones)) \(store.config.currency.premium)")
                CurrencyChip(icon: AnyView(Image(systemName: "shippingbox.fill").foregroundStyle(Theme.bone)),
                             value: "\(BigNumber.format(s.pedigree)) · \(NumberFormatting.multiplier(store.sim.prestigeMultiplier(s)))")
                    .accessibilityLabel("\(BigNumber.format(s.pedigree)) \(store.config.currency.prestige)")
                Spacer()
                IconButton(symbol: "trophy.fill", badge: store.unclaimedAchievements) { showAchievements = true }
                    .accessibilityLabel("Achievements")
                IconButton(symbol: "gearshape.fill", badge: 0) { showSettings = true }
                    .accessibilityLabel("Settings")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(Theme.card.opacity(0.6))
    }
}

/// Recruited founders (Diesel, Yeti) shown in the header, reacting with the
/// original game's poses and speech lines.
struct HeaderDogs: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        let dogs = [DogID.diesel, DogID.yeti].filter { store.state.managers[$0.rawValue]?.recruited == true }
        HStack(alignment: .bottom, spacing: -6) {
            ForEach(dogs, id: \.self) { dog in
                let barking = store.bark?.dog == dog
                DogSpriteView(dog: dog, pose: barking ? store.bark!.pose : .idle,
                              height: dog == .diesel ? 58 : 46, facingLeft: dog == .yeti,
                              hopCount: barking ? 1 : 0)
                    .overlay(alignment: .top) {
                        if barking, let text = store.bark?.text {
                            SpeechBubbleView(text: text, tint: Theme.color(for: dog))
                                .fixedSize()
                                .offset(x: dog == .diesel ? -50 : -40, y: -6)
                                .transition(.scale.combined(with: .opacity))
                                .zIndex(2)
                        }
                    }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: store.bark)
        .frame(height: 60)
    }
}

struct CurrencyChip: View {
    let icon: AnyView
    let value: String
    var body: some View {
        HStack(spacing: 5) {
            icon
            Text(value).font(.game(.footnote, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.12)))
    }
}

struct IconButton: View {
    let symbol: String
    let badge: Int
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Theme.card))
                .overlay(Circle().strokeBorder(Theme.ink.opacity(0.12)))
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text("\(badge)").font(.game(.caption2, weight: .heavy)).foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Color.red))
                            .offset(x: 4, y: -4)
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

struct ToastView: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        Group {
            if let t = store.toast {
                HStack(spacing: 10) {
                    Image(systemName: t.icon).font(.title3.bold()).foregroundStyle(Theme.bone)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                        Text(t.detail).font(.game(.caption)).foregroundStyle(Theme.inkSoft).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .gameCard(tint: Theme.bone, padding: 12)
                .padding(.horizontal, 16)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { store.toast = nil }
                .id(t.id)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: store.toast)
    }
}

/// Shown while the development mock "plays" a rewarded ad. Clearly labelled.
struct MockAdOverlay: View {
    let label: String
    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 14) {
                Pill(text: label, tint: .red)
                Image(systemName: "play.rectangle.fill").font(.system(size: 54)).foregroundStyle(.white)
                Text("Simulated rewarded ad").font(.game(.title3, weight: .heavy)).foregroundStyle(.white)
                Text("No real ad network is connected. In a release build this would be a real ad.")
                    .font(.game(.footnote)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                ProgressView().tint(.white)
            }
            .padding(30)
        }
        .accessibilityElement(children: .combine)
    }
}
