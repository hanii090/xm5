import Foundation
import Observation
import XM5Core

struct ListeningScene: Identifiable, Codable {
    enum BuiltIn: String, CaseIterable {
        case focus, commute, calls

        var scene: ListeningScene {
            switch self {
            case .focus: ListeningScene(id: rawValue, name: nil, mode: "noise-cancelling", speakToChat: false)
            case .commute: ListeningScene(id: rawValue, name: nil, mode: "ambient", ambient: 12, focusOnVoice: false)
            case .calls: ListeningScene(id: rawValue, name: nil, mode: "ambient", ambient: 16, focusOnVoice: true)
            }
        }
    }

    let id: String
    var name: String?
    let mode: String
    var ambient: UInt8?
    var focusOnVoice: Bool?
    var speakToChat: Bool?
    var dsee: Bool?
    var eqPreset: String?
    var customEQ: CapturedEQ?

    var displayName: ActivityValue { name.map(ActivityValue.literal) ?? .key("scene." + id) }
    var defaultDescription: String? { name == nil ? "scene." + id + "Description" : nil }

    var symbol: String {
        switch BuiltIn(rawValue: id) {
        case .focus: "moon.stars"
        case .commute: "tram"
        case .calls: "phone"
        case nil: "slider.horizontal.3"
        }
    }

    func supports(_ model: HeadsetModel) -> Bool {
        guard model.isReady, model.mode != nil, let mode = listeningModeFromId(id: mode) else { return false }
        return model.device?.modes.contains { $0.mode == mode } == true
    }

    func apply(to model: HeadsetModel) {
        guard supports(model), let device = model.device, let mode = listeningModeFromId(id: mode) else { return }
        model.activity.local("activity.scene", detail: displayName)
        model.change(.mode(mode: mode))
        if mode == .ambient, let capability = device.ambient {
            if let ambient, model.ambientLevel != nil {
                model.change(.ambientLevel(level: min(max(ambient, capability.minLevel), capability.maxLevel)))
            }
            if let focusOnVoice, capability.focusOnVoice, model.focusOnVoice != nil {
                model.change(.focusOnVoice(on: focusOnVoice))
            }
        }
        if let speakToChat, model.features[.speakToChat] != nil {
            model.change(.feature(feature: .speakToChat, on: speakToChat))
        }
        if let dsee, model.features[.dsee] != nil {
            model.change(.feature(feature: .dsee, on: dsee))
        }
        guard let layout = device.equalizer, model.equalizer != nil else { return }
        if let customEQ, let bands = customEQ.bands(for: layout) {
            model.change(.equalizerBands(bands: bands))
        } else if customEQ == nil, let eqPreset, let preset = eqPresets().first(where: { eqPresetName(preset: $0) == eqPreset }) {
            model.change(.equalizerPreset(preset: preset))
        }
    }
}

/// Stores values rather than a binding-generated enum, so saved scenes can be read across builds.
enum CapturedEQ: Codable {
    case five(Int8, [Int8])
    case ten([UInt8])

    init(_ bands: EqBands) {
        switch bands {
        case .five(let bass, let values): self = .five(bass, values)
        case .ten(let values): self = .ten(Array(values))
        }
    }

    func bands(for layout: EqLayout) -> EqBands? {
        switch (self, layout) {
        case (.five(let bass, let values), .fiveBands) where values.count == 5
            && (-10...10).contains(bass) && values.allSatisfy({ (-10...10).contains($0) }):
            .five(clearBass: bass, bands: values)
        case (.ten(let values), .tenBands) where values.count == 10 && values.allSatisfy({ $0 <= 12 }):
            .ten(bands: Data(values))
        default: nil
        }
    }
}

@Observable
final class Scenes {
    private static let defaultsKey = "ListeningScenes"
    private static let builtIns = ListeningScene.BuiltIn.allCases.map(\.scene)
    private let defaults: UserDefaults?
    private var custom: [ListeningScene]

    var all: [ListeningScene] { Self.builtIns + custom }

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        custom = defaults?.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode([ListeningScene].self, from: $0) } ?? []
    }

    @discardableResult
    func capture(name: String, from model: HeadsetModel) -> Bool {
        let title = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
        guard !title.isEmpty, model.isReady, let mode = model.mode else { return false }
        var scene = ListeningScene(
            id: UUID().uuidString, name: title, mode: mode.sceneID, ambient: model.ambientLevel,
            focusOnVoice: model.focusOnVoice, speakToChat: model.features[.speakToChat], dsee: model.features[.dsee])
        if let eq = model.equalizer {
            if eq.preset == .manual { scene.customEQ = CapturedEQ(eq.bands) }
            else if eqPresets().contains(eq.preset) { scene.eqPreset = eqPresetName(preset: eq.preset) }
        }
        custom.append(scene)
        save()
        model.activity.local("activity.sceneSaved", detail: scene.displayName)
        return true
    }

    func remove(_ scene: ListeningScene, from model: HeadsetModel) {
        guard let index = custom.firstIndex(where: { $0.id == scene.id }) else { return }
        custom.remove(at: index)
        save()
        model.activity.local("activity.sceneRemoved", detail: scene.displayName)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(custom) else { return }
        defaults?.set(data, forKey: Self.defaultsKey)
    }
}
