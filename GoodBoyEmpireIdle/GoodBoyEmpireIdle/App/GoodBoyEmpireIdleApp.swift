import SwiftUI

/// Entry point (same lifecycle pattern as the original GoodBoyEmpireApp):
/// the store resumes on `.active` (offline earnings) and saves on anything else.
@main
struct GoodBoyEmpireIdleApp: App {
    @StateObject private var store = GameStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        store.activate()
                    } else {
                        store.suspend()
                    }
                }
        }
    }
}
