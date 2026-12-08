import AppKit
import SwiftUI
import XM5Core

enum Page: Int, CaseIterable, Identifiable {
    case overview = 1, noise, sound, devices, headset, scenes, activity, settings

    var id: Int { rawValue }
    var titleKey: String {
        switch self {
        case .overview: "page.overview"
        case .noise: "page.noise"
        case .sound: "page.sound"
        case .devices: "page.devices"
        case .headset: "page.headset"
        case .scenes: "page.scenes"
        case .activity: "page.activity"
        case .settings: "page.settings"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .noise: "waveform.path"
        case .sound: "slider.vertical.3"
        case .devices: "laptopcomputer.and.iphone"
        case .headset: "headphones"
        case .scenes: "sparkles.rectangle.stack"
        case .activity: "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }

    var shortcut: String { "⌘\(rawValue)" }
}

struct MenuActions {
    let openRelease: () -> Void
    let editEqualizer: () -> Void
    let powerOff: () -> Void
    let connect: () -> Void
    let applyScene: (ListeningScene) -> Void
    let openAtLogin: (Bool) -> Void
    let loginSettings: () -> Void
    let bluetoothSettings: () -> Void
    let quit: () -> Void
}

struct MenuView: View {
    let model: HeadsetModel
    let updater: Updater
    let calls: Calls
    let shortcut: ModeShortcut
    let batteryAlerts: BatteryAlerts
    let popUp: ModePopUp
    let options: MenuOptions
    let scenes: Scenes
    let actions: MenuActions
    @Environment(\.xm5ImagePreview) private var isImagePreview
    @State private var sceneName = ""
    @FocusState private var editingSceneName: Bool

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(.primary.opacity(0.08)).frame(width: 1)
            VStack(spacing: 0) {
                header
                if isImagePreview {
                    pageLayout.frame(maxHeight: .infinity, alignment: .topLeading)
                } else {
                    ScrollView { pageLayout }
                        .defaultScrollAnchor(.top)
                        .id(options.page)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(width: XM5Style.panelSize.width, height: XM5Style.panelSize.height)
        .tint(XM5Style.accent)
        .environment(\.locale, Locale(identifier: options.code))
        .environment(\.layoutDirection, options.direction)
        .id(options.code)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 9) {
                Image(nsImage: XM5Style.mark)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 31, height: 31)
                    .clipShape(.rect(cornerRadius: 8))
                    .accessibilityHidden(true)
                Text("XM5")
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .tracking(-0.8)
            }
            .padding(.horizontal, 9)
            .padding(.top, 3)

            VStack(spacing: 4) {
                ForEach(Page.allCases) { page in
                    Button {
                        options.page = page
                    } label: {
                        NavRow(page: page, selected: options.page == page)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(options.page == page ? .isSelected : [])
                    .help(L10n.text(page.titleKey) + "   " + page.shortcut)
                }
            }
            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Circle().fill(model.isReady ? XM5Style.accent : Color.secondary.opacity(0.6))
                    .frame(width: 6, height: 6)
                Text(L10n.text(connectionKey))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(.horizontal, 9)
            .padding(.bottom, 3)
            .accessibilityElement(children: .combine)
        }
        .padding(13)
        .frame(width: 174, height: XM5Style.panelSize.height, alignment: .topLeading)
        .background(.primary.opacity(0.035))
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(L10n.text(options.page.titleKey))
                .font(.system(size: 25, weight: .semibold))
                .tracking(-0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 10)
            GlassAction(title: "command.connect", symbol: "link", shortcut: "⌘K", action: actions.connect)
            GlassAction(title: "command.refresh", symbol: "arrow.clockwise", shortcut: "⌘R", action: model.refresh)
        }
        .padding(.horizontal, 23)
        .padding(.top, 22)
        .padding(.bottom, 18)
    }

    private var pageLayout: some View {
        pageContent
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 23)
            .padding(.bottom, 22)
    }

    @ViewBuilder
    private var pageContent: some View {
        switch options.page {
        case .overview: overview
        case .noise: withDevice { noise($0) }
        case .sound: withDevice { sound($0) }
        case .devices: devices
        case .headset: withDevice { headset($0) }
        case .scenes: scenePage
        case .activity: activityPage
        case .settings: settings
        }
    }

    @ViewBuilder
    private func withDevice<Content: View>(@ViewBuilder content: (Device) -> Content) -> some View {
        if model.isReady, let device = model.device { content(device) }
        else { disconnected }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 16) {
            deviceHero
            if model.isReady {
                if let device = model.device, !device.modes.isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        sectionTitle("noise.mode")
                        modeButtons(device)
                    }
                }
                VStack(alignment: .leading, spacing: 9) {
                    sectionTitle("page.scenes")
                    HStack(spacing: 8) {
                        ForEach(Array(scenes.all.prefix(3))) { scene in
                            Button {
                                actions.applyScene(scene)
                            } label: {
                                Label(scene.displayName.text, systemImage: scene.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, minHeight: 33)
                            }
                            .buttonStyle(TileButton())
                            .disabled(!scene.supports(model))
                        }
                    }
                }
                if let notice = options.sceneNotice {
                    Text(notice).font(.caption).foregroundStyle(.secondary)
                }
                if model.equalizer != nil || !model.connectedDevices.isEmpty {
                    HStack(spacing: 8) {
                        if let equalizer = model.equalizer {
                            overviewLink(.sound, title: "sound.equalizer", detail: L10n.text(equalizer.preset.titleKey))
                        }
                        if let source = model.connectedDevices.first(where: \.playing) {
                            overviewLink(.devices, title: "device.playFrom", detail: source.name)
                        }
                    }
                }
            } else {
                disconnected
            }
        }
    }

    private func overviewLink(_ page: Page, title: String, detail: String) -> some View {
        Button {
            options.page = page
        } label: {
            HStack(spacing: 8) {
                Image(systemName: page.symbol).foregroundStyle(XM5Style.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.text(title)).font(.caption).foregroundStyle(.secondary)
                    Text(detail).font(.system(size: 12, weight: .medium)).lineLimit(1)
                }
                Spacer(minLength: 5)
                Image(systemName: "chevron.forward").font(.system(size: 9, weight: .semibold))
            }
            .padding(10)
        }
        .buttonStyle(TileButton())
    }

    private var deviceHero: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 17)
                    .fill(.linearGradient(
                        colors: [Color(red: 0.12, green: 0.19, blue: 0.12), Color(red: 0.055, green: 0.085, blue: 0.065)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(nsImage: XM5Style.mark)
                    .resizable()
                    .scaledToFill()
            }
            .frame(width: 72, height: 72)
            .clipShape(.rect(cornerRadius: 17))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(model.device?.model ?? model.name ?? "WH-1000XM5")
                    .font(.system(size: 22, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 6) {
                    if let brand = model.device?.brand {
                        Text(brandName(brand: brand))
                    } else if !model.isReady {
                        Text(L10n.text(connectionKey))
                    }
                    if let codec = model.codec {
                        Text(codec)
                            .monospaced()
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.primary.opacity(0.07), in: .rect(cornerRadius: 4))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 5) {
                if let battery = model.battery { BatteryLabel(title: nil, battery: battery) }
                if let left = model.leftBattery { BatteryLabel(title: "device.left", battery: left) }
                if let right = model.rightBattery { BatteryLabel(title: "device.right", battery: right) }
                if let battery = model.caseBattery { BatteryLabel(title: "device.case", battery: battery) }
                if let firmware = model.firmware {
                    Text(L10n.format("device.firmware", firmware)).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 19)
                .fill(.linearGradient(colors: [XM5Style.accent.opacity(0.13), .primary.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 19).strokeBorder(.primary.opacity(0.09))
        }
    }

    private var connectionKey: String {
        switch model.connection {
        case .connected: model.isReady ? "connection.ready" : "connection.connecting"
        case .connecting: "connection.connecting"
        case .searching: "connection.offline"
        case .unsupported: "connection.unsupported"
        }
    }

    private var disconnected: some View {
        VStack(alignment: .leading, spacing: 11) {
            if connectionKey == "connection.connecting" {
                HStack(spacing: 9) {
                    ProgressView().controlSize(.small)
                    Text(L10n.text("connection.connecting")).foregroundStyle(.secondary)
                }
            } else {
                let key = switch model.connection {
                case .unsupported: "connection.unsupportedDetail"
                default: model.connectionFailed ? "connection.failed" : "connection.pair"
                }
                Text(L10n.text(key)).foregroundStyle(.secondary)
                if !model.disconnectedHeadsets.isEmpty {
                    ForEach(model.disconnectedHeadsets) { device in
                        Button {
                            model.connect(device.id)
                        } label: {
                            Label(L10n.format("device.connectNamed", device.name), systemImage: "link")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                Button(L10n.text("command.bluetooth"), action: actions.bluetoothSettings)
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .modifier(Card())
    }

    private func modeButtons(_ device: Device) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { modeTiles(device) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) { modeTiles(device) }
        }
    }

    @ViewBuilder
    private func modeTiles(_ device: Device) -> some View {
        ForEach(device.modes, id: \.mode) { option in
            Button {
                model.change(.mode(mode: option.mode))
            } label: {
                VStack(spacing: 7) {
                    Image(systemName: option.mode.symbol).font(.system(size: 17, weight: .medium))
                    Text(L10n.text(option.mode.titleKey))
                        .font(.system(size: 11, weight: .medium))
                        .multilineTextAlignment(.center)
                }
                .frame(minWidth: 80, maxWidth: .infinity, minHeight: 58)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
            }
            .buttonStyle(TileButton(selected: model.mode == option.mode))
            .accessibilityAddTraits(model.mode == option.mode ? .isSelected : [])
            .disabled(model.mode == nil)
        }
    }

    private func noise(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if !device.modes.isEmpty { modeButtons(device) }
            if model.mode == .ambient, let ambient = device.ambient {
                VStack(alignment: .leading, spacing: 11) {
                    if model.ambientLevel != nil {
                        HStack {
                            Text(L10n.text("noise.level")).fontWeight(.medium)
                            Spacer()
                            Text(model.ambientLevel ?? ambient.minLevel, format: .number)
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                        Slider(value: Binding(
                            get: { Double(model.ambientLevel ?? ambient.minLevel) },
                            set: { model.change(.ambientLevel(level: UInt8($0.rounded()))) }
                        ), in: Double(ambient.minLevel)...Double(ambient.maxLevel), step: 1)
                        .accessibilityLabel(L10n.text("noise.level"))
                    }
                    if ambient.focusOnVoice, let on = model.focusOnVoice {
                        Toggle(isOn: Binding(get: { on }, set: { model.change(.focusOnVoice(on: $0)) })) {
                            Label(L10n.text("noise.voice"), systemImage: "waveform.and.mic")
                        }
                        .toggleStyle(.switch)
                    }
                }
                .padding(15)
                .modifier(Card())
            }
            if Calls.isSupported, device.modes.contains(where: { $0.mode == .ambient }) {
                preference("noise.calls", symbol: "phone.and.waveform", current: calls.isOn) { calls.isOn = $0 }
            }
        }
    }

    private func sound(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            if model.equalizer != nil {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        sectionTitle("sound.equalizer")
                        Spacer()
                        Button(action: actions.editEqualizer) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(L10n.text("sound.openEditor"))
                        .help(L10n.text("sound.openEditor"))
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 13)
                    EqualizerView(model: model, embedded: true)
                }
                .modifier(Card())
            }
            if model.features[.dsee] != nil {
                VStack(spacing: 0) { featureToggle(.dsee, symbol: "waveform") }.modifier(Card())
            }
            if device.equalizer == nil, model.features[.dsee] == nil {
                empty("sound.unavailable", symbol: "speaker.slash")
            } else if device.equalizer != nil, model.equalizer == nil {
                empty("device.reading", symbol: "waveform")
            }
        }
    }

    private var devices: some View {
        VStack(alignment: .leading, spacing: 15) {
            if model.isReady {
                deviceHero
                if model.device?.tested == false {
                    Text(L10n.text("device.untested")).font(.caption).foregroundStyle(.secondary)
                }
                if !model.connectedDevices.isEmpty {
                    sectionTitle("device.playFrom")
                    VStack(spacing: 0) {
                        ForEach(model.connectedDevices, id: \.id) { device in
                            Button {
                                model.change(.playFrom(id: device.id))
                            } label: {
                                HStack {
                                    Label(device.name, systemImage: "speaker.wave.2")
                                    Spacer()
                                    if device.playing {
                                        Text(L10n.text("device.playing")).foregroundStyle(XM5Style.accent)
                                    }
                                }
                                .padding(12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(device.playing ? .isSelected : [])
                        }
                    }
                    .modifier(Card())
                }
                if !model.pairedDevices.isEmpty {
                    sectionTitle("device.paired")
                    VStack(spacing: 0) {
                        ForEach(model.pairedDevices, id: \.id) { device in
                            HStack {
                                Label(device.name, systemImage: device.thisDevice ? "laptopcomputer" : "dot.radiowaves.left.and.right")
                                Spacer()
                                if device.thisDevice {
                                    Text(L10n.text("device.thisMac")).foregroundStyle(.secondary)
                                } else {
                                    Button(L10n.text(device.connected ? "device.disconnect" : "device.connect")) {
                                        model.change(device.connected ? .disconnectDevice(id: device.id) : .connectDevice(id: device.id))
                                    }
                                }
                            }
                            .padding(12)
                        }
                    }
                    .modifier(Card())
                }
            } else {
                disconnected
            }
        }
    }

    private func headset(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                featureToggle(.speakToChat, symbol: "bubble.left.and.bubble.right")
                if device.speakToChatOptions, model.features[.speakToChat] == true {
                    if let sensitivity = model.voiceSensitivity {
                        controlPicker("headset.sensitivity", selection: sensitivity, options: voiceSensitivities(), key: \.titleKey) {
                            model.change(.voiceSensitivity(sensitivity: $0))
                        }
                    }
                    if let end = model.speakToChatEnd {
                        controlPicker("headset.chatEnd", selection: end, options: speakToChatEnds(), key: \.titleKey) {
                            model.change(.speakToChatEnd(end: $0))
                        }
                    }
                }
                featureToggle(.pauseWhenTakenOff, symbol: "pause.circle")
                featureToggle(.voicePrompts, symbol: "speaker.wave.2.bubble")
                featureToggle(.actionButtonNoiseCancelling, symbol: "button.programmable")
                if let choice = model.autoOff {
                    Picker(L10n.text("headset.autoOff"), selection: Binding(get: { choice }, set: { model.change(.autoOff(autoOff: $0)) })) {
                        ForEach(device.autoOff, id: \.self) { Text($0.activityValue.text).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .padding(12)
                }
                if let choice = model.noiseButton {
                    controlPicker("headset.button", selection: choice, options: device.noiseButton, key: \.titleKey) {
                        model.change(.noiseButton(choice: $0))
                    }
                }
            }
            .modifier(Card())
            if device.powerOff {
                Button(role: .destructive, action: actions.powerOff) {
                    Label(L10n.text("headset.power"), systemImage: "power")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var scenePage: some View {
        VStack(alignment: .leading, spacing: 13) {
            if let notice = options.sceneNotice {
                Label(notice, systemImage: "checkmark.circle").font(.callout).foregroundStyle(XM5Style.accent)
            } else if !model.isReady {
                Text(L10n.text("scene.connect")).foregroundStyle(.secondary)
            }
            ForEach(Array(scenes.all.enumerated()), id: \.element.id) { index, scene in
                HStack(spacing: 10) {
                    Button {
                        actions.applyScene(scene)
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: scene.symbol)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(XM5Style.accent)
                                .frame(width: 36, height: 36)
                                .background(XM5Style.accent.opacity(0.1), in: .rect(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(scene.displayName.text).fontWeight(.semibold)
                                if let key = scene.defaultDescription {
                                    Text(L10n.text(key)).font(.caption).foregroundStyle(.secondary)
                                } else if let mode = listeningModeFromId(id: scene.mode) {
                                    Text(L10n.text(mode.titleKey)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                            if index < 9 {
                                Text("⌃⌘\(index + 1)")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Image(systemName: "play.fill").font(.system(size: 10, weight: .semibold))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!scene.supports(model))
                    if scene.name != nil {
                        Button(role: .destructive) {
                            scenes.remove(scene, from: model)
                            options.sceneNotice = nil
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(L10n.text("scene.remove"))
                        .help(L10n.text("scene.remove"))
                    }
                }
                .padding(11)
                .modifier(Card())
            }
            if model.isReady, model.mode != nil, !isImagePreview {
                HStack {
                    TextField(L10n.text("scene.name"), text: $sceneName)
                        .textFieldStyle(.roundedBorder)
                        .focused($editingSceneName)
                        .onSubmit(saveScene)
                    Button(L10n.text("scene.save"), action: saveScene)
                        .buttonStyle(.borderedProminent)
                        .disabled(sceneName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Text(L10n.text("scene.saveHelp")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func saveScene() {
        guard scenes.capture(name: sceneName, from: model) else { return }
        sceneName = ""
        editingSceneName = false
        options.sceneNotice = L10n.text("activity.sceneSaved")
    }

    private var activityPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.activity.entries.isEmpty {
                empty("activity.empty", symbol: "clock.arrow.circlepath")
            } else {
                HStack {
                    Text(L10n.text("activity.help")).font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 10)
                    Button(action: model.activity.clearFinished) {
                        Text(L10n.text("activity.clear"))
                            .font(.caption)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(TileButton())
                        .disabled(model.activity.entries.allSatisfy { $0.status == .pending })
                }
                LazyVStack(spacing: 0) {
                    ForEach(model.activity.entries) { entry in
                        ActivityRow(entry: entry)
                        if entry.id != model.activity.entries.last?.id {
                            Divider().padding(.horizontal, 12)
                        }
                    }
                }
                .modifier(Card())
            }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(spacing: 0) {
                Picker(selection: Binding(get: { options.language }, set: { value in
                    options.language = value
                    options.sceneNotice = nil
                    let name = L10n.supported.first { $0.code == value }?.name
                    model.activity.local("settings.language", detail: name.map(ActivityValue.literal) ?? .key("settings.system"))
                })) {
                    Text(L10n.text("settings.system")).tag("")
                    ForEach(L10n.supported, id: \.code) { item in Text(item.name).tag(item.code) }
                } label: {
                    Label(L10n.text("settings.language"), systemImage: "globe")
                }
                .pickerStyle(.menu)
                .padding(12)
                Divider().padding(.horizontal, 12)
                preference("settings.reconnect", symbol: "arrow.clockwise", current: options.automaticallyReconnect) {
                    options.automaticallyReconnect = $0
                    model.reconnectPreferenceChanged()
                }
                Divider().padding(.horizontal, 12)
                Toggle(isOn: Binding(get: { options.opensAtLogin }, set: actions.openAtLogin)) {
                    Label(L10n.text("settings.login"), systemImage: "arrow.up.forward.app")
                }
                .toggleStyle(.switch)
                .padding(12)
                if let issue = options.loginIssue {
                    HStack(alignment: .firstTextBaseline) {
                        Text(L10n.text(issue)).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.text("settings.openLoginSettings"), action: actions.loginSettings)
                    }
                    .padding([.horizontal, .bottom], 12)
                }
            }
            .modifier(Card())

            VStack(spacing: 0) {
                preference("settings.battery", symbol: "battery.75percent", current: options.showsBattery) { options.showsBattery = $0 }
                preference("settings.alerts", symbol: "bell.badge", current: batteryAlerts.isOn) { batteryAlerts.isOn = $0 }
                preference("settings.popup", symbol: "rectangle.inset.topright.filled", current: popUp.isOn) { popUp.isOn = $0 }
                preference("settings.globalMode", symbol: "keyboard", current: shortcut.isOn) { shortcut.isOn = $0 }
            }
            .modifier(Card())

            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("settings.shortcuts")
                shortcutHelp("settings.pages", key: "⌘1…⌘8")
                shortcutHelp("settings.sceneKeys", key: "⌃⌘1…⌃⌘9")
                shortcutHelp("command.connect", key: "⌘K")
                shortcutHelp("command.refresh", key: "⌘R")
            }
            .padding(13)
            .modifier(Card())

            HStack {
                Button(L10n.text("command.quit"), action: actions.quit).buttonStyle(.bordered)
                Spacer()
                if let version = updater.availableVersion {
                    Button(L10n.format("settings.update", version), action: actions.openRelease)
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    private func shortcutHelp(_ title: String, key: String) -> some View {
        HStack {
            Text(L10n.text(title)).foregroundStyle(.secondary)
            Spacer()
            Text(key).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
        }
    }

    private func preference(_ key: String, symbol: String, current: Bool, change: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { current }, set: { value in
            change(value)
            model.activity.local(key, detail: .key(value ? "value.on" : "value.off"))
        })) {
            Label(L10n.text(key), systemImage: symbol)
        }
        .toggleStyle(.switch)
        .padding(12)
    }

    @ViewBuilder
    private func featureToggle(_ feature: Feature, symbol: String) -> some View {
        if let on = model.features[feature] {
            Toggle(isOn: Binding(get: { on }, set: { model.change(.feature(feature: feature, on: $0)) })) {
                Label(L10n.text(feature.titleKey), systemImage: symbol)
            }
            .toggleStyle(.switch)
            .padding(12)
        }
    }

    private func controlPicker<T: Hashable>(
        _ title: String, selection: T, options: [T], key: KeyPath<T, String>, change: @escaping (T) -> Void
    ) -> some View {
        Picker(L10n.text(title), selection: Binding(get: { selection }, set: change)) {
            ForEach(options, id: \.self) { Text(L10n.text($0[keyPath: key])).tag($0) }
        }
        .pickerStyle(.menu)
        .padding(12)
    }

    private func sectionTitle(_ key: String) -> some View {
        Text(L10n.text(key))
            .font(.system(size: 13, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private func empty(_ key: String, symbol: String) -> some View {
        VStack(spacing: 11) {
            Image(systemName: symbol).font(.system(size: 28, weight: .light)).foregroundStyle(XM5Style.accent)
            Text(L10n.text(key)).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 154)
        .padding(16)
        .modifier(Card())
    }
}
