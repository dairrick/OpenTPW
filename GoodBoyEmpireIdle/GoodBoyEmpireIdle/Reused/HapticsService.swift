import UIKit

// REUSED unchanged from the original Good Boy Empire project.

/// Small vibrations for taps, purchases and celebrations.
/// Turned on/off from the More tab (stored in UserDefaults under `HapticsService.settingKey`).
@MainActor
enum HapticsService {
    nonisolated static let settingKey = "settings.hapticsEnabled"

    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true
    }

    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let notifier = UINotificationFeedbackGenerator()

    static func dig() { guard isEnabled else { return }; light.impactOccurred(intensity: 0.7) }
    static func purchase() { guard isEnabled else { return }; medium.impactOccurred() }
    static func celebrate() { guard isEnabled else { return }; notifier.notificationOccurred(.success) }
    static func denied() { guard isEnabled else { return }; notifier.notificationOccurred(.warning) }
}
