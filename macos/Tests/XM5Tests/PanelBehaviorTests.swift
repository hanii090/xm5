import AppKit
import Carbon.HIToolbox
import Foundation
import XCTest
import XM5Core
@testable import XM5

final class PanelBehaviorTests: XCTestCase {
    func testShortcutsRouteEightPagesAndNineScenes() {
        for page in Page.allCases {
            let key = String(page.rawValue)
            XCTAssertEqual(PanelCommand(key: key, keyCode: 0, modifiers: .command), .page(page))
            XCTAssertEqual(PanelCommand(key: key, keyCode: 0, modifiers: [.control, .command]), .scene(page.rawValue - 1))
        }
        XCTAssertNil(PanelCommand(key: "9", keyCode: UInt16(kVK_ANSI_9), modifiers: .command))
        XCTAssertEqual(PanelCommand(key: "9", keyCode: 0, modifiers: [.control, .command]), .scene(8))
        XCTAssertEqual(PanelCommand(key: "&", keyCode: UInt16(kVK_ANSI_1), modifiers: .command), .page(.overview))
        XCTAssertEqual(PanelCommand(key: "k", keyCode: 0, modifiers: .command), .connect)
        XCTAssertEqual(PanelCommand(key: "r", keyCode: 0, modifiers: .command), .refresh)
        XCTAssertNil(PanelCommand(key: "r", keyCode: 0, modifiers: [.command, .shift]))
    }

    func testLocaleRespectsExplicitChoiceAndNormalizesMacLanguageIdentifiers() {
        XCTAssertEqual(L10n.resolve(selection: "ur", preferred: ["en-GB"]), "ur")
        XCTAssertEqual(L10n.resolve(selection: "", preferred: ["sv-SE", "zh_TW"]), "zh-Hant")
        XCTAssertEqual(L10n.resolve(selection: "", preferred: ["zh-Hans-HK"]), "zh-Hans")
        XCTAssertEqual(L10n.resolve(selection: "", preferred: ["pt-PT"]), "pt-BR")
        XCTAssertEqual(L10n.resolve(selection: "invalid", preferred: ["sv-SE"]), "en")
        for language in L10n.supported {
            XCTAssertNotEqual(L10n.text("page.settings", code: language.code), "page.settings")
            if language.code != "en" {
                XCTAssertNotEqual(L10n.text("page.settings", code: language.code), "Settings")
            }
        }
    }

    func testActivityRequiresMatchingReadbackAndKeepsNewerRequestsPending() {
        let model = connectedModel()
        var sent: [Setting] = []
        model.send = { sent.append($0) }

        model.change(.mode(mode: .noiseCancelling))
        model.change(.mode(mode: .off))
        XCTAssertEqual(sent, [.mode(mode: .noiseCancelling), .mode(mode: .off)])
        XCTAssertEqual(model.activity.entries.map(\.status), [.pending, .superseded])

        model.apply(.mode(mode: .noiseCancelling))
        XCTAssertEqual(model.mode, .off)
        XCTAssertEqual(model.activity.entries.map(\.status), [.pending, .superseded])

        model.apply(.mode(mode: .off))
        XCTAssertEqual(model.activity.entries.map(\.status), [.confirmed, .superseded])

        model.apply(.mode(mode: .ambient))
        XCTAssertEqual(model.activity.entries.map(\.status), [.reported, .confirmed, .superseded])
    }

    func testLosingTheConnectionLeavesWritesUnconfirmed() {
        let model = connectedModel()
        model.change(.mode(mode: .noiseCancelling))
        model.reset(to: .searching)
        XCTAssertNil(model.mode)
        XCTAssertEqual(model.activity.entries.first?.status, .unconfirmed)
    }

    func testScenePersistsAndReappliesManualEqualizerWithNewHeadsetReading() {
        let suite = "xm5.tests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { return XCTFail("Could not load test preferences") }
        defer { defaults.removePersistentDomain(forName: suite) }

        let model = connectedModel()
        let original = EqBands.five(clearBass: 1, bands: [1, 0, -2, 0, 1])
        model.apply(.equalizer(equalizer: Equalizer(preset: .manual, bands: original)))
        XCTAssertTrue(Scenes(defaults: defaults).capture(name: " Writing ", from: model))

        let scenes = Scenes(defaults: defaults)
        guard let saved = scenes.all.last else { return XCTFail("Missing saved scene") }
        XCTAssertEqual(saved.name, "Writing")
        model.apply(.mode(mode: .noiseCancelling))
        model.apply(.equalizer(equalizer: Equalizer(preset: .off, bands: .five(clearBass: 0, bands: [0, 0, 0, 0, 0]))))

        var sent: [Setting] = []
        model.send = { sent.append($0) }
        saved.apply(to: model)
        XCTAssertTrue(sent.contains(.mode(mode: .ambient)))
        XCTAssertTrue(sent.contains(.equalizerBands(bands: original)))
        XCTAssertEqual(model.activity.entries.filter { $0.status == .pending }.count, 2)
        model.apply(.equalizer(equalizer: Equalizer(preset: .manual, bands: original)))
        XCTAssertEqual(model.activity.entries.first?.status, .confirmed)
    }

    private func connectedModel() -> HeadsetModel {
        let model = HeadsetModel(activity: ActivityHistory(defaults: nil))
        model.connection = .connected(name: "WH-1000XM5")
        model.device = serviceUuids().lazy.compactMap { headsetFor(name: "WH-1000XM5", service: $0) }.first?.device()
        model.apply(.mode(mode: .ambient))
        return model
    }
}
