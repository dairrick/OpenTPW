#if DEBUG
import SwiftUI
import IdleEngine

/// Development-only tools. The whole file (and every GameStore.debug* function)
/// is compiled out of Release builds by `#if DEBUG`.
struct DebugPanel: View {
    @EnvironmentObject var store: GameStore
    @State private var confirmReset = false
    @State private var showJSON = false

    var body: some View {
        Form {
            Section("Currency") {
                Button("+ Bones (x10 current, min 1,000)") { store.debugGrantCoins(multiplier: 10) }
                Button("+ Bones (x1,000 current)") { store.debugGrantCoins(multiplier: 1_000) }
                Button("+100 Golden Bones") { store.debugGrantGoldenBones(100) }
            }
            Section("Unlocks") {
                Button("Open every business in this territory") { store.debugUnlockAllBusinesses() }
                Button("Recruit every dog (incl. paid)") { store.debugRecruitAll() }
                Button("Open every territory") { store.debugUnlockAllTerritories() }
                Button("Make Bury the Bones available") { store.debugMakePrestigeEligible() }
                Button("Reset ability cooldowns") { store.debugResetAbilityCooldowns() }
            }
            Section("Kennel") {
                Button("Own every wardrobe item") { store.debugUnlockWardrobe() }
                Button("+1 hour career XP for every dog") { store.debugCareerXP(hours: 1) }
                Button("+8 hours career XP for every dog") { store.debugCareerXP(hours: 8) }
            }
            Section("Time") {
                Button("Simulate 1 hour offline") { store.debugSimulateOffline(hours: 1) }
                Button("Simulate 8 hours offline") { store.debugSimulateOffline(hours: 8) }
                Button("Simulate 48 hours offline (tests the cap)") { store.debugSimulateOffline(hours: 48) }
                Picker("Game speed", selection: $store.timeScale) {
                    Text("1x").tag(1.0)
                    Text("5x").tag(5.0)
                    Text("25x").tag(25.0)
                    Text("100x").tag(100.0)
                }
            }
            Section("Monetization (mocks)") {
                Text("Ads: \(store.ads.label) · Purchases: \(store.purchases.label)").font(.footnote)
                Button("Simulate rewarded ad: Treat Frenzy") { Task { await store.claimBoost("treatFrenzy") } }
                Button("Simulate purchase: Starter Pack") { Task { await store.buyStoreItem("starterPack") } }
                Button("Simulate purchase: No Ads Forever") { Task { await store.buyStoreItem("noAds") } }
                Button("Simulate purchase: Waffles (dog)") { Task { await store.buyStoreItem("dogWaffles") } }
                Button("Simulate purchase: Pug Pals Pack") { Task { await store.buyStoreItem("pugPack") } }
            }
            Section("Save") {
                Button("Save now") { store.save() }
                Button("Show raw save") { showJSON = true }
                Button("Reset all progress", role: .destructive) { confirmReset = true }
            }
        }
        .navigationTitle("Developer tools")
        .confirmationDialog("Erase this save and start over?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { store.debugReset() }
        }
        .sheet(isPresented: $showJSON) {
            ScrollView { Text(store.debugSaveJSON).font(.system(.caption2, design: .monospaced)).padding().textSelection(.enabled) }
        }
    }
}
#endif
