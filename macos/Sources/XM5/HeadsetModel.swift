import Foundation
import Observation
import XM5Core

struct PairedHeadset: Identifiable {
    let id: String
    let name: String
}

/// What the app knows about the headset, whatever its brand. The menu reads
/// it; `change(_:)` updates it right away and asks the link to tell the
/// headset.
@Observable
final class HeadsetModel {
    enum Connection: Equatable {
        case searching
        case connecting(name: String)
        case connected(name: String)
        case unsupported(name: String, reason: String)
    }

    /// Print protocol updates; set XM5_DEBUG to turn on.
    private static let debug = ProcessInfo.processInfo.environment["XM5_DEBUG"] != nil

    var connection = Connection.searching {
        didSet { if Self.debug, connection != oldValue { print("connection:", connection) } }
    }
    /// Which controls the headset has, once its driver knows.
    var device: Device?
    var battery: Battery?
    /// Earbuds report each side and the case instead of `battery`.
    var leftBattery: Battery?
    var rightBattery: Battery?
    var caseBattery: Battery?
    var codec: String?
    var firmware: String?
    var mode: ListeningMode?
    var ambientLevel: UInt8?
    var focusOnVoice: Bool?
    var features: [Feature: Bool] = [:]
    var autoOff: AutoOff?
    var noiseButton: NoiseButton?
    var voiceSensitivity: VoiceSensitivity?
    var speakToChatEnd: SpeakToChatEnd?
    var equalizer: Equalizer?
    @ObservationIgnored private var lastEqualizerReading: Equalizer?
    /// The devices the headset is connected to, when it says.
    var connectedDevices: [ConnectedDevice] = []
    /// The devices the headset is paired with, when it says.
    var pairedDevices: [PairedDevice] = []
    /// Supported headsets paired with this Mac but not connected right now.
    var disconnectedHeadsets: [PairedHeadset] = []
    var preferredHeadsetID: String?
    /// A problem to show while not connected, e.g. a failed connection.
    var connectionFailed = false
    let activity: ActivityHistory

    init(activity: ActivityHistory = ActivityHistory()) {
        self.activity = activity
    }

    var isReady: Bool {
        if case .connected = connection { return device != nil }
        return false
    }

    /// Set by the link: sends a change to the headset.
    @ObservationIgnored var send: (Setting) -> Void = { _ in }
    /// Set by the link: connects a paired headset by name.
    @ObservationIgnored var connect: (String) -> Void = { _ in }
    @ObservationIgnored var refresh: () -> Void = {}
    @ObservationIgnored var reconnectPreferenceChanged: () -> Void = {}

    var name: String? {
        switch connection {
        case .searching: nil
        case .connecting(let name), .connected(let name), .unsupported(let name, _): name
        }
    }

    func apply(_ update: Update) {
        if Self.debug { print("update:", update) }
        let updateNames: [String: String]
        switch update {
        case .connectedDevices(let devices): updateNames = Dictionary(devices.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        case .pairedDevices(let devices): updateNames = Dictionary(devices.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        default: updateNames = [:]
        }
        let waiting = activity.observe(update) { updateNames[$0] ?? self.deviceName($0) }
        switch update {
        case .device(let device): self.device = device
        case .unsupported(let reason):
            if let name { connection = .unsupported(name: name, reason: reason) }
        case .firmware(let version): firmware = version
        case .codec(let name): codec = name
        case .battery(let value): battery = value
        case .earbuds(let left, let right):
            leftBattery = left
            rightBattery = right
        case .caseBattery(let value): caseBattery = value
        case .mode(let value):
            if !waiting.contains(.mode) { mode = value }
        case .ambientLevel(let value):
            if !waiting.contains(.ambientLevel) { ambientLevel = value }
        case .focusOnVoice(let value):
            if !waiting.contains(.focusOnVoice) { focusOnVoice = value }
        case .feature(let feature, let value):
            if !waiting.contains(.feature(feature)) { features[feature] = value }
        case .autoOff(let value):
            if !waiting.contains(.autoOff) { autoOff = value }
        case .noiseButton(let value):
            if !waiting.contains(.noiseButton) { noiseButton = value }
        case .voiceSensitivity(let value):
            if !waiting.contains(.voiceSensitivity) { voiceSensitivity = value }
        case .speakToChatEnd(let value):
            if !waiting.contains(.speakToChatEnd) { speakToChatEnd = value }
        case .equalizer(let value):
            lastEqualizerReading = value
            if !waiting.contains(.equalizer) { equalizer = value }
        case .connectedDevices(let devices):
            if !waiting.contains(.playback) { connectedDevices = devices }
        case .pairedDevices(let devices):
            pairedDevices = devices.map { device in
                guard waiting.contains(.pairedDevice(device.id)),
                    let current = pairedDevices.first(where: { $0.id == device.id })
                else { return device }
                return current
            }
        }
    }

    private func deviceName(_ id: String) -> String {
        connectedDevices.first { $0.id == id }?.name
            ?? pairedDevices.first { $0.id == id }?.name
            ?? L10n.text("device.headphones")
    }

    /// Forgets the headset's state, e.g. after it disconnects.
    func reset(to connection: Connection) {
        activity.disconnect()
        self.connection = connection
        device = nil
        battery = nil
        leftBattery = nil
        rightBattery = nil
        caseBattery = nil
        codec = nil
        firmware = nil
        mode = nil
        ambientLevel = nil
        focusOnVoice = nil
        features = [:]
        autoOff = nil
        noiseButton = nil
        voiceSensitivity = nil
        speakToChatEnd = nil
        equalizer = nil
        lastEqualizerReading = nil
        connectedDevices = []
        pairedDevices = []
    }

    /// The headset's battery, or the emptier earbud's.
    var lowestBattery: Battery? {
        battery ?? [leftBattery, rightBattery].compactMap { $0 }.min { $0.level < $1.level }
    }

    /// Switches to the listening mode after the current one, in the order the
    /// menu lists them, and back to the first after the last.
    func switchToNextMode() {
        guard let modes = device?.modes.map(\.mode), !modes.isEmpty else { return }
        let next = mode.flatMap { modes.firstIndex(of: $0) }.map { modes[($0 + 1) % modes.count] } ?? modes[0]
        change(.mode(mode: next))
    }

    /// Applies a change the user made and sends it to the headset, unless
    /// nothing actually changed (a slider reports every position).
    @discardableResult
    func change(_ setting: Setting) -> Bool {
        guard isReady, assign(setting) else { return false }
        activity.begin(setting, deviceName: deviceName)
        send(setting)
        return true
    }

    func expireActivity() {
        for setting in activity.expire() {
            if setting.activityKey == .equalizer, let lastEqualizerReading {
                equalizer = lastEqualizerReading
            } else {
                assign(setting)
            }
        }
    }

    @discardableResult
    private func assign(_ setting: Setting) -> Bool {
        switch setting {
        case .mode(let mode):
            guard self.mode != mode else { return false }
            self.mode = mode
        case .ambientLevel(let level):
            guard ambientLevel != level else { return false }
            ambientLevel = level
        case .focusOnVoice(let on):
            guard focusOnVoice != on else { return false }
            focusOnVoice = on
        case .feature(let feature, let on):
            guard features[feature] != on else { return false }
            features[feature] = on
        case .autoOff(let value):
            guard autoOff != value else { return false }
            autoOff = value
        case .noiseButton(let choice):
            guard noiseButton != choice else { return false }
            noiseButton = choice
        case .voiceSensitivity(let sensitivity):
            guard voiceSensitivity != sensitivity else { return false }
            voiceSensitivity = sensitivity
        case .speakToChatEnd(let end):
            guard speakToChatEnd != end else { return false }
            speakToChatEnd = end
        case .equalizerPreset(let preset):
            guard var equalizer, equalizer.preset != preset else { return false }
            equalizer.preset = preset
            self.equalizer = equalizer
        case .equalizerBands(let bands):
            let value = Equalizer(preset: .manual, bands: bands)
            guard equalizer != nil, equalizer != value else { return false }
            equalizer = value
        case .playFrom(let id):
            guard connectedDevices.contains(where: { $0.id == id && !$0.playing }) else { return false }
            for index in connectedDevices.indices {
                connectedDevices[index].playing = connectedDevices[index].id == id
            }
        case .connectDevice(let id):
            guard let index = pairedDevices.firstIndex(where: { $0.id == id && !$0.connected }) else { return false }
            pairedDevices[index].connected = true
        case .disconnectDevice(let id):
            // Not this Mac: the app talks to the headset through it.
            guard let index = pairedDevices.firstIndex(where: { $0.id == id && $0.connected && !$0.thisDevice })
            else { return false }
            pairedDevices[index].connected = false
        case .powerOff:
            break
        }
        return true
    }
}
