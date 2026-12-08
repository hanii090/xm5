import AppKit
import Carbon.HIToolbox
import Observation
import ServiceManagement
import SwiftUI

enum PanelCommand: Equatable {
    case page(Page), scene(Int), connect, refresh, quit, close

    init?(key: String?, keyCode: UInt16, modifiers flags: NSEvent.ModifierFlags) {
        let modifiers = flags.intersection([.command, .control, .option, .shift])
        if keyCode == UInt16(kVK_Escape), modifiers.isEmpty { self = .close; return }

        let digit = key.flatMap(Int.init) ?? Self.digitKeys.firstIndex(of: keyCode).map { $0 + 1 }
        if modifiers == [.command, .control], let digit, (1...9).contains(digit) {
            self = .scene(digit - 1)
            return
        }
        guard modifiers == .command else { return nil }
        if let digit, let page = Page(rawValue: digit) { self = .page(page); return }
        switch key?.lowercased() {
        case "k": self = .connect
        case "r": self = .refresh
        case "q": self = .quit
        default:
            switch keyCode {
            case UInt16(kVK_ANSI_K): self = .connect
            case UInt16(kVK_ANSI_R): self = .refresh
            default: return nil
            }
        }
    }

    private static let digitKeys: [UInt16] = [
        UInt16(kVK_ANSI_1), UInt16(kVK_ANSI_2), UInt16(kVK_ANSI_3), UInt16(kVK_ANSI_4),
        UInt16(kVK_ANSI_5), UInt16(kVK_ANSI_6), UInt16(kVK_ANSI_7), UInt16(kVK_ANSI_8), UInt16(kVK_ANSI_9),
    ]
}

@MainActor
final class StatusMenu: NSObject {
    private let model: HeadsetModel
    private let popUp: ModePopUp
    private let scenes: Scenes
    private let options = MenuOptions()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = MenuPanel()
    private var monitors: [Any] = []
    private var observingSystemLanguage: NSObjectProtocol?

    init(
        model: HeadsetModel, updater: Updater, calls: Calls, shortcut: ModeShortcut, batteryAlerts: BatteryAlerts,
        popUp: ModePopUp, scenes: Scenes
    ) {
        self.model = model
        self.popUp = popUp
        self.scenes = scenes
        super.init()

        let actions = MenuActions(
            openRelease: { [weak self] in self?.close(); updater.openRelease() },
            editEqualizer: { [weak self] in self?.close(); EqualizerWindow.show(model: model) },
            powerOff: { [weak self] in self?.close(); self?.confirmPowerOff() },
            connect: { [weak self] in self?.connect() },
            applyScene: { [weak self] in self?.apply($0) },
            openAtLogin: { [weak self] in self?.setOpenAtLogin($0) },
            loginSettings: { [weak self] in self?.close(); SMAppService.openSystemSettingsLoginItems() },
            bluetoothSettings: { [weak self] in self?.close(); NSWorkspace.shared.open(Self.bluetoothSettingsURL) },
            quit: { NSApp.terminate(nil) }
        )
        let view = MenuView(
            model: model, updater: updater, calls: calls, shortcut: shortcut, batteryAlerts: batteryAlerts,
            popUp: popUp, options: options, scenes: scenes, actions: actions
        )
        panel.setContent(view)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        statusItem.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        observingSystemLanguage = NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.options.systemLanguages = Locale.preferredLanguages }
        }
        observe()
    }

    private static let bluetoothSettingsURL = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!

    func show() {
        syncLoginStatus()
        guard !panel.isVisible else { return }
        let size = XM5Style.panelSize
        let point = anchor(size: size)
        panel.setFrame(NSRect(x: point.x, y: point.y - size.height, width: size.width, height: size.height), display: true)
        panel.makeKeyAndOrderFront(nil)
        statusItem.button?.highlight(true)
        popUp.menuIsOpen = true
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            },
            NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
                var result: NSEvent? = event
                MainActor.assumeIsolated {
                    if let self { result = self.handle(event) }
                }
                return result
            },
        ].compactMap { $0 }
    }

    func close() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        statusItem.button?.highlight(false)
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        popUp.menuIsOpen = false
        options.sceneNotice = nil
    }

    @objc private func togglePanel() {
        if panel.isVisible { close() } else { show() }
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        if event.type != .keyDown {
            if event.window !== panel, event.window !== statusItem.button?.window { close() }
            return event
        }
        guard event.window === panel, let command = PanelCommand(
            key: event.charactersIgnoringModifiers, keyCode: event.keyCode, modifiers: event.modifierFlags
        ) else { return event }
        guard !event.isARepeat else { return nil }
        switch command {
        case .close: close()
        case .page(let page): options.page = page
        case .scene(let index):
            if scenes.all.indices.contains(index) { apply(scenes.all[index]) }
        case .connect: connect()
        case .refresh: model.refresh()
        case .quit: NSApp.terminate(nil)
        }
        return nil
    }

    private func connect() {
        options.page = .devices
        guard !model.isReady else { return }
        let paired = model.disconnectedHeadsets
        let target = paired.first(where: { $0.id == model.preferredHeadsetID }) ?? (paired.count == 1 ? paired[0] : nil)
        if let target { model.connect(target.id) } else { model.refresh() }
    }

    private func apply(_ scene: ListeningScene) {
        guard scene.supports(model) else {
            options.page = .scenes
            options.sceneNotice = nil
            return
        }
        scene.apply(to: model)
        options.sceneNotice = L10n.format("scene.sent", scene.displayName.text)
    }

    private func syncLoginStatus() {
        let status = SMAppService.mainApp.status
        options.opensAtLogin = status == .enabled || status == .requiresApproval
        options.loginIssue = status == .requiresApproval ? "settings.loginApproval" : nil
    }

    private func setOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            syncLoginStatus()
            model.activity.local("settings.login", detail: .key(options.loginIssue ?? (enabled ? "value.on" : "value.off")))
        } catch {
            syncLoginStatus()
            if options.loginIssue == nil { options.loginIssue = "settings.loginFailed" }
        }
    }

    private func anchor(size: CGSize) -> NSPoint {
        let button = statusItem.button
        let window = button?.window
        guard let screen = window?.screen ?? NSScreen.main else { return .zero }
        let visible = screen.visibleFrame
        let x = visible.maxX - size.width - 10
        if let button, let window, window.occlusionState.contains(.visible) {
            let icon = window.convertToScreen(button.convert(button.bounds, to: nil))
            return NSPoint(
                x: max(visible.minX + 10, min(icon.midX - size.width / 2, x)),
                y: min(visible.maxY, icon.minY) - 5
            )
        }
        return NSPoint(x: x, y: visible.maxY - 5)
    }

    private func confirmPowerOff() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = L10n.format("headset.powerQuestion", model.name ?? L10n.text("device.headphones"))
        alert.informativeText = L10n.text("headset.powerDetail")
        alert.addButton(withTitle: L10n.text("headset.power"))
        alert.addButton(withTitle: L10n.text("command.cancel"))
        if alert.runModal() == .alertFirstButtonReturn { model.change(.powerOff) }
    }

    private func observe() {
        withObservationTracking {
            _ = (model.connection, model.device, model.mode, options.showsBattery, options.code)
            _ = (model.battery, model.leftBattery, model.rightBattery)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        updateIcon()
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let mode = model.mode.map { L10n.text($0.titleKey) }
        let description = mode ?? L10n.text(model.isReady ? "connection.ready" : "connection.offline")
        button.image = XM5Style.statusIcon
        button.toolTip = "XM5 · " + description
        button.setAccessibilityLabel("XM5 · " + description)
        button.appearsDisabled = !model.isReady

        let battery = options.showsBattery ? model.lowestBattery : nil
        statusItem.length = battery == nil ? NSStatusItem.squareLength : NSStatusItem.variableLength
        button.imagePosition = battery == nil ? .imageOnly : .imageLeading
        button.title = battery.map { "\($0.level)%" } ?? ""
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    }
}

private final class MenuPanel: NSPanel {
    init() {
        super.init(
            contentRect: CGRect(origin: .zero, size: XM5Style.panelSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
        )
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }

    func setContent(_ view: some View) {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        contentView = XM5Style.surface(host, frame: CGRect(origin: .zero, size: XM5Style.panelSize), radius: 24)
    }
}
