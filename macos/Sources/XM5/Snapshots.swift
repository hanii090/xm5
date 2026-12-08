import AppKit
import SwiftUI
import XM5Core

/// Renders the released interface with a simulated WH-1000XM5 for documentation.
@MainActor
enum Snapshots {
    nonisolated static var folder: URL? {
        ProcessInfo.processInfo.environment["XM5_SNAPSHOTS"].map { URL(fileURLWithPath: $0) }
    }

    static func sampleModel() -> HeadsetModel {
        let model = HeadsetModel(activity: ActivityHistory(defaults: nil))
        model.connection = .connected(name: "WH-1000XM5")
        model.device = serviceUuids().lazy.compactMap { headsetFor(name: "WH-1000XM5", service: $0) }.first?.device()
        model.apply(.battery(battery: Battery(level: 80, charging: false)))
        model.apply(.codec(name: "AAC"))
        model.apply(.firmware(version: "2.4.1"))
        model.apply(.mode(mode: .ambient))
        model.apply(.ambientLevel(level: 14))
        model.apply(.focusOnVoice(on: true))
        model.apply(.feature(feature: .speakToChat, on: false))
        model.apply(.feature(feature: .dsee, on: true))
        model.apply(.feature(feature: .pauseWhenTakenOff, on: true))
        model.apply(.autoOff(autoOff: .whenTakenOff))
        model.apply(.noiseButton(choice: .noiseCancellingAmbient))
        model.apply(.equalizer(equalizer: Equalizer(preset: .manual, bands: .five(clearBass: 3, bands: [2, 1, 0, 1, 3]))))
        model.change(.mode(mode: .noiseCancelling))
        model.apply(.mode(mode: .noiseCancelling))
        model.change(.feature(feature: .speakToChat, on: true))
        model.apply(.feature(feature: .speakToChat, on: true))
        model.apply(.voiceSensitivity(sensitivity: .auto))
        model.apply(.speakToChatEnd(end: .standard))
        model.connectedDevices = [
            ConnectedDevice(id: "mac", name: "This Mac", playing: true),
            ConnectedDevice(id: "phone", name: "Phone", playing: false),
        ]
        model.apply(.mode(mode: .ambient))
        model.change(.feature(feature: .dsee, on: false))
        _ = model.activity.expire(now: .now.addingTimeInterval(19))
        model.apply(.feature(feature: .dsee, on: true))
        return model
    }

    static func take(into folder: URL) -> Bool {
        let captures: [(Page, ColorScheme, String)] = [
            (.overview, .light, "overview-light"), (.overview, .dark, "overview-dark"),
            (.scenes, .dark, "scenes-dark"), (.activity, .dark, "activity-dark"),
        ]
        let model = sampleModel()
        let options = MenuOptions()
        let actions = MenuActions(
            openRelease: {}, editEqualizer: {}, powerOff: {}, connect: {}, applyScene: { _ in },
            openAtLogin: { _ in }, loginSettings: {}, bluetoothSettings: {}, quit: {}
        )
        let menu = MenuView(
            model: model, updater: Updater(), calls: Calls(model: model),
            shortcut: ModeShortcut(model: model, registerHotKey: false),
            batteryAlerts: BatteryAlerts(model: model), popUp: ModePopUp(model: model),
            options: options, scenes: Scenes(defaults: nil), actions: actions
        )

        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (page, scheme, filename) in captures {
                options.page = page
                let colors = scheme == .dark
                    ? [Color(red: 0.16, green: 0.21, blue: 0.17), Color(red: 0.09, green: 0.115, blue: 0.105)]
                    : [Color(red: 0.96, green: 0.98, blue: 0.94), Color(red: 0.89, green: 0.93, blue: 0.88)]
                let view = menu
                    .environment(\.colorScheme, scheme)
                    .environment(\.xm5ImagePreview, true)
                    .background(.linearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(.rect(cornerRadius: 24))
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                guard let image = renderer.cgImage,
                    let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { return false }
                try bytes.write(to: folder.appendingPathComponent(filename + ".png"))
            }
            return true
        } catch {
            NSLog("XM5: \(error)")
            return false
        }
    }
}
