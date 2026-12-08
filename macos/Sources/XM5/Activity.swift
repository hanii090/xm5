import Foundation
import Observation
import XM5Core

enum ActivityValue: Codable, Equatable {
    case key(String)
    case literal(String)
    case formatted(String, String)

    var text: String {
        switch self {
        case .key(let key): L10n.text(key)
        case .literal(let value): value
        case .formatted(let key, let value): L10n.format(key, value)
        }
    }
}

struct ActivityEntry: Codable, Identifiable {
    enum Status: String, Codable {
        case pending, confirmed, reported, unconfirmed, superseded, local

        var key: String { "status." + rawValue }
    }

    let id: UUID
    let date: Date
    let title: ActivityValue
    let detail: ActivityValue?
    var status: Status
}

enum SettingKey: Hashable {
    case mode, ambientLevel, focusOnVoice, feature(Feature), autoOff, noiseButton
    case voiceSensitivity, speakToChatEnd, equalizer, playback, pairedDevice(String), powerOff
}

@Observable
final class ActivityHistory {
    private struct Pending {
        let id: UUID
        let setting: Setting
        let deadline: Date
    }

    private static let historyKey = "ActivityHistory"
    private static let capacity = 200
    private static let timeout: TimeInterval = 18

    private(set) var entries: [ActivityEntry]
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private var pending: [SettingKey: Pending] = [:]
    @ObservationIgnored private var reported: [SettingKey: Setting] = [:]
    @ObservationIgnored private var saveTimer: Timer?

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        let saved = defaults?.data(forKey: Self.historyKey)
            .flatMap { try? JSONDecoder().decode([ActivityEntry].self, from: $0) } ?? []
        entries = Array(saved.prefix(Self.capacity)).map { entry in
            var entry = entry
            if entry.status == .pending { entry.status = .unconfirmed }
            return entry
        }
    }

    func begin(_ setting: Setting, deviceName: (String) -> String, now: Date = .now) {
        let key = setting.activityKey
        if let previous = pending[key] { mark(previous.id, .superseded) }
        let label = setting.activityLabel(deviceName: deviceName)
        let id = add(label.title, detail: label.detail, status: .pending, at: now)
        pending[key] = Pending(id: id, setting: setting, deadline: now.addingTimeInterval(Self.timeout))
    }

    /// Only a matching value reported by the headset can confirm a change.
    /// An older value may arrive while a newer write is still in the queue.
    func observe(_ update: Update, deviceName: (String) -> String) -> Set<SettingKey> {
        var waiting = Set<SettingKey>()
        for setting in update.activityReadings {
            let key = setting.activityKey
            let previous = reported.updateValue(setting, forKey: key)
            if let change = pending[key] {
                if change.setting.matches(readback: setting) {
                    mark(change.id, .confirmed)
                    pending.removeValue(forKey: key)
                } else {
                    waiting.insert(key)
                }
            } else if let previous, setting != previous {
                let label = setting.activityLabel(deviceName: deviceName)
                add(label.title, detail: label.detail, status: .reported)
            }
        }
        return waiting
    }

    func local(_ key: String, detail: ActivityValue? = nil) {
        add(.key(key), detail: detail, status: .local)
    }

    func expire(now: Date = .now) -> [Setting] {
        let expired = pending.filter { $0.value.deadline <= now }
        for (key, change) in expired {
            mark(change.id, .unconfirmed)
            pending.removeValue(forKey: key)
        }
        return expired.keys.compactMap { reported[$0] }
    }

    func disconnect() {
        for change in pending.values { mark(change.id, .unconfirmed) }
        pending.removeAll()
        reported.removeAll()
    }

    func clearFinished() {
        entries.removeAll { $0.status != .pending }
        flush()
    }

    func flush() {
        saveTimer?.invalidate()
        saveTimer = nil
        guard let defaults, let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: Self.historyKey)
    }

    @discardableResult
    private func add(
        _ title: ActivityValue, detail: ActivityValue?, status: ActivityEntry.Status, at date: Date = .now
    ) -> UUID {
        let id = UUID()
        entries.insert(ActivityEntry(id: id, date: date, title: title, detail: detail, status: status), at: 0)
        if entries.count > Self.capacity { entries.removeLast(entries.count - Self.capacity) }
        scheduleSave()
        return id
    }

    private func mark(_ id: UUID, _ status: ActivityEntry.Status) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].status = status
        scheduleSave()
    }

    private func scheduleSave() {
        guard defaults != nil, saveTimer == nil else { return }
        let timer = Timer(timeInterval: 0.6, repeats: false) { [weak self] _ in self?.flush() }
        RunLoop.main.add(timer, forMode: .common)
        saveTimer = timer
    }
}

extension Setting {
    var activityKey: SettingKey {
        switch self {
        case .mode: .mode
        case .ambientLevel: .ambientLevel
        case .focusOnVoice: .focusOnVoice
        case .feature(let feature, _): .feature(feature)
        case .autoOff: .autoOff
        case .noiseButton: .noiseButton
        case .voiceSensitivity: .voiceSensitivity
        case .speakToChatEnd: .speakToChatEnd
        case .equalizerPreset, .equalizerBands: .equalizer
        case .playFrom: .playback
        case .connectDevice(let id), .disconnectDevice(let id): .pairedDevice(id)
        case .powerOff: .powerOff
        }
    }

    fileprivate func matches(readback: Setting) -> Bool {
        if case .equalizerPreset(.manual) = self, case .equalizerBands = readback { return true }
        return self == readback
    }

    fileprivate func activityLabel(deviceName: (String) -> String) -> (title: ActivityValue, detail: ActivityValue?) {
        switch self {
        case .mode(let mode): (.key("noise.mode"), .key(mode.titleKey))
        case .ambientLevel(let level): (.key("noise.level"), .literal(String(level)))
        case .focusOnVoice(let on): (.key("noise.voice"), .key(on ? "value.on" : "value.off"))
        case .feature(let feature, let on): (.key(feature.titleKey), .key(on ? "value.on" : "value.off"))
        case .autoOff(let value): (.key("headset.autoOff"), value.activityValue)
        case .noiseButton(let value): (.key("headset.button"), .key(value.titleKey))
        case .voiceSensitivity(let value): (.key("headset.sensitivity"), .key(value.titleKey))
        case .speakToChatEnd(let value): (.key("headset.chatEnd"), .key(value.titleKey))
        case .equalizerPreset(let preset): (.key("sound.equalizer"), .key(preset.titleKey))
        case .equalizerBands: (.key("sound.equalizer"), .key("eq.manual"))
        case .playFrom(let id): (.key("device.playFrom"), .literal(deviceName(id)))
        case .connectDevice(let id): (.key("device.connect"), .literal(deviceName(id)))
        case .disconnectDevice(let id): (.key("device.disconnect"), .literal(deviceName(id)))
        case .powerOff: (.key("headset.power"), nil)
        }
    }
}

private extension Update {
    var activityReadings: [Setting] {
        switch self {
        case .mode(let mode): [.mode(mode: mode)]
        case .ambientLevel(let level): [.ambientLevel(level: level)]
        case .focusOnVoice(let on): [.focusOnVoice(on: on)]
        case .feature(let feature, let on): [.feature(feature: feature, on: on)]
        case .autoOff(let value): [.autoOff(autoOff: value)]
        case .noiseButton(let value): [.noiseButton(choice: value)]
        case .voiceSensitivity(let value): [.voiceSensitivity(sensitivity: value)]
        case .speakToChatEnd(let value): [.speakToChatEnd(end: value)]
        case .equalizer(let equalizer):
            equalizer.preset == .manual
                ? [.equalizerBands(bands: equalizer.bands)] : [.equalizerPreset(preset: equalizer.preset)]
        case .connectedDevices(let devices): devices.first(where: \.playing).map { [.playFrom(id: $0.id)] } ?? []
        case .pairedDevices(let devices):
            devices.map { $0.connected ? .connectDevice(id: $0.id) : .disconnectDevice(id: $0.id) }
        default: []
        }
    }
}
