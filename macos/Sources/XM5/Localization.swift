import Foundation
import Observation
import SwiftUI
import XM5Core

enum AppResources {
    static let bundle = Bundle.main.url(forResource: "XM5_XM5", withExtension: "bundle")
        .flatMap(Bundle.init(url:)) ?? Bundle.module
}

enum L10n {
    static let preferenceKey = "AppLanguage"
    static let supported: [(code: String, name: String)] = [
        ("en", "English"), ("ar", "العربية"), ("de", "Deutsch"), ("es", "Español"),
        ("fr", "Français"), ("hi", "हिन्दी"), ("id", "Bahasa Indonesia"), ("it", "Italiano"),
        ("ja", "日本語"), ("ko", "한국어"), ("nl", "Nederlands"), ("pl", "Polski"),
        ("pt-BR", "Português (Brasil)"), ("ru", "Русский"), ("tr", "Türkçe"), ("ur", "اردو"),
        ("zh-Hans", "简体中文"), ("zh-Hant", "繁體中文"),
    ]

    static func resolve(selection: String, preferred: [String] = Locale.preferredLanguages) -> String {
        if supported.contains(where: { $0.code == selection }) { return selection }
        for identifier in preferred {
            let parts = identifier.replacingOccurrences(of: "_", with: "-").lowercased().split(separator: "-")
            guard let language = parts.first else { continue }
            if language == "zh" {
                if parts.contains("hans") { return "zh-Hans" }
                return parts.contains(where: { ["hant", "tw", "hk", "mo"].contains($0) }) ? "zh-Hant" : "zh-Hans"
            }
            if language == "pt" { return "pt-BR" }
            if let match = supported.first(where: { $0.code == language }) { return match.code }
        }
        return "en"
    }

    static var code: String {
        resolve(selection: UserDefaults.standard.string(forKey: preferenceKey) ?? "")
    }

    static func text(_ key: String, code: String = code) -> String {
        let fallback = bundles["en"]?.localizedString(forKey: key, value: nil, table: nil) ?? key
        return bundles[code]?.localizedString(forKey: key, value: fallback, table: nil) ?? fallback
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        let code = code
        return String(format: text(key, code: code), locale: Locale(identifier: code), arguments: arguments)
    }

    private static let bundles = Dictionary(uniqueKeysWithValues: supported.compactMap { language -> (String, Bundle)? in
        let resources = AppResources.bundle
        let url = resources.url(forResource: language.code, withExtension: "lproj")
            ?? resources.url(forResource: language.code.lowercased(), withExtension: "lproj")
        guard let url, let bundle = Bundle(url: url)
        else { return nil }
        return (language.code, bundle)
    })
}

@MainActor
@Observable
final class MenuOptions {
    private static let batteryKey = "ShowBatteryInMenuBar"

    var page: Page = .overview
    var showsBattery = UserDefaults.standard.bool(forKey: MenuOptions.batteryKey) {
        didSet { UserDefaults.standard.set(showsBattery, forKey: Self.batteryKey) }
    }
    var automaticallyReconnect = UserDefaults.standard.object(forKey: HeadsetLink.reconnectKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(automaticallyReconnect, forKey: HeadsetLink.reconnectKey) }
    }
    var language = UserDefaults.standard.string(forKey: L10n.preferenceKey) ?? "" {
        didSet { UserDefaults.standard.set(language, forKey: L10n.preferenceKey) }
    }
    var systemLanguages = Locale.preferredLanguages
    var code: String { L10n.resolve(selection: language, preferred: systemLanguages) }
    var direction: LayoutDirection { ["ar", "ur"].contains(code) ? .rightToLeft : .leftToRight }
    var sceneNotice: String?
    var opensAtLogin = false
    var loginIssue: String?
}

extension ListeningMode {
    var titleKey: String { "mode." + sceneID }

    var sceneID: String {
        switch self {
        case .noiseCancelling: "noise-cancelling"
        case .noiseCancellingLow: "noise-cancelling-low"
        case .windReduction: "wind-reduction"
        case .ambient: "ambient"
        case .off: "off"
        }
    }

    var symbol: String {
        switch self {
        case .noiseCancelling: "waveform.slash"
        case .noiseCancellingLow: "waveform"
        case .windReduction: "wind"
        case .ambient: "ear"
        case .off: "power"
        }
    }
}

extension Feature {
    var titleKey: String {
        switch self {
        case .speakToChat: "feature.speak"
        case .dsee: "feature.dsee"
        case .voicePrompts: "feature.prompts"
        case .pauseWhenTakenOff: "feature.pause"
        case .actionButtonNoiseCancelling: "feature.action"
        }
    }
}

extension AutoOff {
    var activityValue: ActivityValue {
        switch self {
        case .never: .key("value.never")
        case .minutes(let minutes): .formatted("value.minutes", String(minutes))
        case .whenTakenOff: .key("value.whenRemoved")
        }
    }
}

extension NoiseButton {
    var titleKey: String {
        switch self {
        case .noiseCancellingAmbientOff: "button.all"
        case .noiseCancellingAmbient: "button.noiseAmbient"
        case .noiseCancellingOff: "button.noiseOff"
        case .ambientOff: "button.ambientOff"
        }
    }
}

extension VoiceSensitivity {
    var titleKey: String {
        switch self {
        case .auto: "value.auto"
        case .high: "value.high"
        case .low: "value.low"
        }
    }
}

extension SpeakToChatEnd {
    var titleKey: String {
        switch self {
        case .short: "value.short"
        case .standard: "value.standard"
        case .long: "value.long"
        case .never: "value.never"
        }
    }
}

extension EqPreset {
    var titleKey: String {
        switch self {
        case .off: "value.off"
        case .bright: "eq.bright"
        case .excited: "eq.excited"
        case .mellow: "eq.mellow"
        case .relaxed: "eq.relaxed"
        case .vocal: "eq.vocal"
        case .trebleBoost: "eq.treble"
        case .bassBoost: "eq.bass"
        case .speech: "eq.speech"
        case .manual: "eq.manual"
        case .custom1: "eq.custom1"
        case .custom2: "eq.custom2"
        case .unknown: "eq.unknown"
        }
    }
}
