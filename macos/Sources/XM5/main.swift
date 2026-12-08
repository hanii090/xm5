import AppKit
import XM5Core

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: HeadsetModel?
    private var link: HeadsetLink?
    private var menu: StatusMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        importLegacyPreferences()
        let model = HeadsetModel()
        self.model = model
        let updater = Updater()
        menu = StatusMenu(
            model: model, updater: updater, calls: Calls(model: model), shortcut: ModeShortcut(model: model),
            batteryAlerts: BatteryAlerts(model: model), popUp: ModePopUp(model: model), scenes: Scenes()
        )
        link = HeadsetLink(model: model)
        updater.start()
    }

    private func importLegacyPreferences() {
        let defaults = UserDefaults.standard
        let imported = "ImportedLegacyPreferences"
        guard !defaults.bool(forKey: imported),
            let previous = UserDefaults(suiteName: "io.github.aecca.sound-connect")
        else { return }
        for key in ["ShowBatteryInMenuBar", "AmbientSoundDuringCalls", "LowBatteryAlerts", "ModeShortcut", "ModeChangePopUp"] {
            if defaults.object(forKey: key) == nil, let value = previous.object(forKey: key) {
                defaults.set(value, forKey: key)
            }
        }
        defaults.set(true, forKey: imported)
    }

    func applicationWillTerminate(_ notification: Notification) {
        link?.close()
    }

    /// XM5 mode links work from Shortcuts, launchers and the terminal.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let model else { return }
        for url in urls where url.scheme == "xm5" && url.host == "mode" {
            if url.lastPathComponent == "next" {
                model.switchToNextMode()
            } else if let mode = listeningModeFromId(id: url.lastPathComponent),
                model.device?.modes.contains(where: { $0.mode == mode }) == true
            {
                model.change(.mode(mode: mode))
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        menu?.show()
        return false
    }
}

setvbuf(stdout, nil, _IOLBF, 0)

if let folder = Snapshots.folder {
    let success = MainActor.assumeIsolated { Snapshots.take(into: folder) }
    exit(success ? 0 : 1)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
