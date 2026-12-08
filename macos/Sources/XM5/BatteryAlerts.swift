import Foundation
import Observation
import XM5Core
import UserNotifications

/// "Low Battery Alerts": a notification when the headset's battery runs low,
/// at 20% and again at 10% and 5%. The shared core decides when. macOS asks once
/// whether XM5 may show notifications, the first time it has one.
@MainActor
@Observable
final class BatteryAlerts: NSObject, UNUserNotificationCenterDelegate {
    private static let key = "LowBatteryAlerts"

    var isOn = UserDefaults.standard.object(forKey: BatteryAlerts.key) as? Bool ?? true {
        didSet { UserDefaults.standard.set(isOn, forKey: Self.key) }
    }

    private let model: HeadsetModel
    @ObservationIgnored private var low = LowBattery()
    /// Which headset `low` is about: another one starts afresh.
    @ObservationIgnored private var watching: String?

    init(model: HeadsetModel) {
        self.model = model
        super.init()
        observe()
    }

    private func observe() {
        withObservationTracking {
            _ = (model.battery, model.leftBattery, model.rightBattery)
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.check()
                self?.observe()
            }
        }
    }

    private func check() {
        if let name = model.name, name != watching {
            watching = name
            low = LowBattery()
        }
        // Earbuds: the emptier one that isn't charging.
        let earbuds = [model.leftBattery, model.rightBattery].compactMap { $0 }.filter { !$0.charging }
        guard let battery = model.battery ?? earbuds.min(by: { $0.level < $1.level }),
            let device = model.device,
            low.update(battery: battery),
            isOn
        else { return }

        let content = UNMutableNotificationContent()
        content.title = L10n.text("battery.low")
        content.body = L10n.format("battery.alert", "\(brandName(brand: device.brand)) \(device.model)", String(battery.level))
        let request = UNNotificationRequest(identifier: "low-battery", content: content, trigger: nil)
        // Only reached with an app bundle: the notification center needs one,
        // and the README snapshots run without.
        UNUserNotificationCenter.current().delegate = self
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            try? await center.add(request)
        }
    }

    /// Shows it even while XM5's menu is open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
