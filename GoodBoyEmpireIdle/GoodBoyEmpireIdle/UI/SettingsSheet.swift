import SwiftUI
import IdleEngine

struct SettingsSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Game") {
                    Toggle("Haptics", isOn: Binding(get: { store.state.settings.haptics }, set: { store.setHaptics($0) }))
                    Toggle("Show guide tips", isOn: Binding(get: { store.state.settings.showTutorial }, set: { store.setTutorial($0) }))
                }
                Section("Your empire") {
                    LabeledContent("Lifetime \(store.config.currency.primary)", value: BigNumber.format(store.state.lifetimeEarnings))
                    LabeledContent("Times buried", value: "\(store.state.prestigeCount)")
                    LabeledContent("Dogs in your pack", value: "\(store.config.managers.filter { store.sim.isRecruited($0.id, store.state) }.count)")
                }
                Section("About") {
                    LabeledContent("Version", value: GameStore.gameVersion)
                    LabeledContent("Ads", value: store.ads.label)
                    LabeledContent("Purchases", value: store.purchases.label)
                    Text("Good Boy Empire: Tycoon is an alternative prototype of Good Boy Empire. Saves are stored on this device only (cloud sync is not implemented yet).")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                #if DEBUG
                Section("Development") {
                    NavigationLink("Developer tools") { DebugPanel() }
                }
                #endif
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
