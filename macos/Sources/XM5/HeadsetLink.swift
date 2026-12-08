import AppKit
import IOBluetooth
import XM5Core

/// Owns the control channel. IOBluetooth callbacks and timers run on the main run loop.
final class HeadsetLink: NSObject, IOBluetoothRFCOMMChannelDelegate {
    static let reconnectKey = "AutomaticallyReconnect"
    private static let lastHeadsetKey = "LastHeadsetAddress"
    private static let retryDelays: [TimeInterval] = [3, 6, 12, 30, 60]
    private static let openTimeout: TimeInterval = 15
    private static let services: [(name: String, uuid: IOBluetoothSDPUUID)] = serviceUuids().compactMap { name in
        sdpUUID(name).map { (name, $0) }
    }
    private static let queriedServices = Set(serviceUuids().flatMap { [$0, channelService(service: $0)] })
        .compactMap(sdpUUID)

    private let model: HeadsetModel
    private var headset: Headset?
    private var channel: IOBluetoothRFCOMMChannel?
    private var channelAddress: String?
    private var channelOpen = false
    private var failures = 0
    private var retry: Timer?
    private var openDeadline: Timer?
    private var linkTimers: [Timer] = []
    private var connection: ConnectionAttempt?
    private var connectNotification: IOBluetoothUserNotification?
    private var lastQueries: [String: Date] = [:]
    private var nextAutomaticConnection = Date.distantPast
    private var nextRefresh = Date.distantPast

    private var automaticallyReconnect: Bool {
        UserDefaults.standard.object(forKey: Self.reconnectKey) as? Bool ?? true
    }

    init(model: HeadsetModel) {
        self.model = model
        super.init()
        model.preferredHeadsetID = UserDefaults.standard.string(forKey: Self.lastHeadsetKey)
        model.send = { [weak self] in self?.send($0) }
        model.connect = { [weak self] in self?.connect(id: $0) }
        model.refresh = { [weak self] in self?.refresh() }
        model.reconnectPreferenceChanged = { [weak self] in
            guard let self, self.automaticallyReconnect else { return }
            self.scheduleAttempt(after: 0.2)
        }
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self, selector: #selector(deviceConnected(_:device:)))
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        attempt()
    }

    private var pairedDevices: [IOBluetoothDevice] {
        IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
    }

    private func attempt() {
        retry?.invalidate()
        retry = nil
        guard channel == nil, connection == nil else { return }

        let devices = pairedDevices
        let last = model.preferredHeadsetID
        let offline = devices.filter { !$0.isConnected() && Self.isCandidate($0) }
        model.disconnectedHeadsets = offline.compactMap { device in
            guard let id = device.addressString else { return nil }
            return PairedHeadset(id: id, name: device.nameOrAddress)
        }
        let connected = devices.filter { $0.isConnected() }
        lastQueries = lastQueries.filter { id, _ in connected.contains { $0.addressString == id } }
        let primary = connected.first(where: { $0.addressString == last })
        let ordered = primary.map { preferred in [preferred] + connected.filter { $0 !== preferred } } ?? connected
        for device in ordered {
            if openChannel(on: device) { return }
        }

        if automaticallyReconnect, Date.now >= nextAutomaticConnection,
            let last, let target = offline.first(where: { $0.addressString == last })
        {
            connect(to: target, requested: false)
            return
        }

        if model.connection != .searching { model.reset(to: .searching) }
        backOff()
    }

    private func openChannel(on device: IOBluetoothDevice) -> Bool {
        guard let id = device.addressString else { return false }
        guard let service = Self.controlService(of: device),
            let record = Self.sdpUUID(channelService(service: service)).flatMap(device.getServiceRecord(for:))
        else {
            if Self.isAudio(device), Date.now.timeIntervalSince(lastQueries[id] ?? .distantPast) >= 15 {
                lastQueries[id] = .now
                device.performSDPQuery(self, uuids: Self.queriedServices)
            }
            return false
        }
        guard let driver = headsetFor(name: device.nameOrAddress, service: service) else { return false }
        var channelID: BluetoothRFCOMMChannelID = 0
        guard record.getRFCOMMChannelID(&channelID) == kIOReturnSuccess else { return false }

        var opened: IOBluetoothRFCOMMChannel?
        let status = device.openRFCOMMChannelAsync(&opened, withChannelID: channelID, delegate: self)
        guard status == kIOReturnSuccess, let opened else {
            opened?.close()
            return false
        }
        channel = opened
        channelAddress = id
        headset = driver
        model.reset(to: .connecting(name: device.nameOrAddress))
        openDeadline = schedule(after: Self.openTimeout) { [weak self] in self?.openFailed(opened) }
        return true
    }

    private func backOff() {
        scheduleAttempt(after: Self.retryDelays[min(failures, Self.retryDelays.count - 1)])
        failures = min(failures + 1, Self.retryDelays.count - 1)
    }

    private func scheduleAttempt(after delay: TimeInterval) {
        retry?.invalidate()
        retry = schedule(after: delay) { [weak self] in self?.attempt() }
    }

    @objc private func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard channel == nil, Self.isCandidate(device) || Self.isAudio(device) else { return }
        failures = 0
        nextAutomaticConnection = .distantPast
        if let id = device.addressString { lastQueries.removeValue(forKey: id) }
        scheduleAttempt(after: 0.8)
    }

    @objc private func didWake() {
        failures = 0
        nextAutomaticConnection = .distantPast
        if channelOpen, let channel, !channel.isOpen() {
            rfcommChannelClosed(channel)
        } else if channelOpen {
            refresh()
        } else {
            scheduleAttempt(after: 0.5)
        }
    }

    @objc private func sdpQueryComplete(_ device: IOBluetoothDevice, status: IOReturn) {
        guard channel == nil, status == kIOReturnSuccess, Self.controlService(of: device) != nil else { return }
        scheduleAttempt(after: 0.2)
    }

    private func connect(id: String) {
        guard channel == nil, connection == nil,
            let device = pairedDevices.first(where: { $0.addressString == id })
        else { return }
        if device.isConnected() { attempt() } else { connect(to: device, requested: true) }
    }

    private func connect(to device: IOBluetoothDevice, requested: Bool) {
        retry?.invalidate()
        retry = nil
        nextAutomaticConnection = .now.addingTimeInterval(30)
        model.connectionFailed = false
        model.reset(to: .connecting(name: device.nameOrAddress))
        let attempt = ConnectionAttempt()
        connection = attempt
        attempt.finish = { [weak self, weak attempt] success in
            guard let self, let attempt, self.connection === attempt else { return }
            self.connection = nil
            if success {
                self.failures = 0
                self.scheduleAttempt(after: 0.7)
            } else {
                self.model.connectionFailed = requested
                self.model.reset(to: .searching)
                self.backOff()
            }
        }
        attempt.deadline = schedule(after: Self.openTimeout) { [weak attempt] in attempt?.complete(false) }
        if device.openConnection(attempt) != kIOReturnSuccess { attempt.complete(false) }
    }

    func rfcommChannelOpenComplete(_ rfcommChannel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        guard rfcommChannel === channel, let headset else { return }
        openDeadline?.invalidate()
        openDeadline = nil
        guard error == kIOReturnSuccess else { return openFailed(rfcommChannel) }

        failures = 0
        channelOpen = true
        model.connectionFailed = false
        if let name = model.name { model.connection = .connected(name: name) }
        handle(headset.start())
        guard channelOpen else { return }
        linkTimers = [
            schedule(after: 0.25, repeats: true) { [weak self] in
                self?.model.expireActivity()
                self?.write(headset.tick())
            },
            schedule(after: 60, repeats: true) { [weak self] in self?.write(headset.refresh()) },
        ]
    }

    private func openFailed(_ failed: IOBluetoothRFCOMMChannel) {
        guard failed === channel, !channelOpen else { return }
        clearChannel()
        failed.close()
        model.reset(to: .searching)
        backOff()
    }

    func rfcommChannelData(
        _ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int
    ) {
        guard rfcommChannel === channel, let headset, let dataPointer, dataLength > 0 else { return }
        handle(headset.receive(bytes: Data(bytes: dataPointer, count: dataLength)))
    }

    func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        guard rfcommChannel === channel else { return }
        clearChannel()
        model.reset(to: .searching)
        scheduleAttempt(after: 1)
    }

    private func clearChannel() {
        channel = nil
        channelAddress = nil
        headset = nil
        channelOpen = false
        openDeadline?.invalidate()
        openDeadline = nil
        linkTimers.forEach { $0.invalidate() }
        linkTimers = []
    }

    func close() {
        retry?.invalidate()
        connection?.finish = nil
        connection?.deadline?.invalidate()
        connection = nil
        connectNotification?.unregister()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        let previous = channel
        clearChannel()
        previous?.close()
        model.activity.disconnect()
        model.activity.flush()
    }

    private func refresh() {
        guard Date.now >= nextRefresh else { return }
        nextRefresh = .now.addingTimeInterval(1)
        if channelOpen, let headset {
            write(headset.readSettings())
        } else {
            attempt()
        }
    }

    private func send(_ setting: Setting) {
        guard channelOpen, let headset else { return }
        if case .powerOff = setting { nextAutomaticConnection = .now.addingTimeInterval(60) }
        write(headset.set(setting: setting))
        if channelOpen { write(headset.verify(setting: setting)) }
    }

    private func handle(_ output: Output) {
        write(output.writes)
        guard channelOpen else { return }
        output.updates.forEach(model.apply)
        if model.isReady, model.mode != nil || model.lowestBattery != nil,
            let address = channelAddress, model.preferredHeadsetID != address
        {
            model.preferredHeadsetID = address
            UserDefaults.standard.set(address, forKey: Self.lastHeadsetKey)
        }
    }

    private func write(_ frames: [Data]) {
        guard let channel, channelOpen else { return }
        for var frame in frames {
            let result = frame.withUnsafeMutableBytes { bytes in
                channel.writeSync(bytes.baseAddress, length: UInt16(bytes.count))
            }
            guard result == kIOReturnSuccess else {
                rfcommChannelClosed(channel)
                channel.close()
                return
            }
        }
    }

    private func schedule(after interval: TimeInterval, repeats: Bool = false, _ block: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: repeats) { _ in block() }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    private static func controlService(of device: IOBluetoothDevice) -> String? {
        services.first { device.getServiceRecord(for: $0.uuid) != nil }?.name
    }

    private static func isCandidate(_ device: IOBluetoothDevice) -> Bool {
        if controlService(of: device) != nil { return true }
        let name = device.nameOrAddress.uppercased()
        return ["WH-1000XM5", "WH-1000XM6", "WF-1000XM", "WH-CH720N", "ULT WEAR", "WH-ULT900N",
            "LINKBUDS S", "WF-LS900N", "QUIETCOMFORT 35", "QC35"].contains { name.contains($0) }
    }

    private static func isAudio(_ device: IOBluetoothDevice) -> Bool {
        device.deviceClassMajor == BluetoothDeviceClassMajor(kBluetoothDeviceClassMajorAudio)
    }

    private static func sdpUUID(_ string: String) -> IOBluetoothSDPUUID? {
        guard let uuid = UUID(uuidString: string) else { return nil }
        return withUnsafeBytes(of: uuid.uuid) { IOBluetoothSDPUUID(bytes: $0.baseAddress, length: 16) }
    }
}

/// A separate target per request keeps late callbacks from completing a newer attempt.
private final class ConnectionAttempt: NSObject {
    var finish: ((Bool) -> Void)?
    var deadline: Timer?

    @objc func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) {
        complete(status == kIOReturnSuccess)
    }

    func complete(_ success: Bool) {
        deadline?.invalidate()
        deadline = nil
        let handler = finish
        finish = nil
        handler?(success)
    }
}
