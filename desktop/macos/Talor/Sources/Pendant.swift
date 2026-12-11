import CoreBluetooth
import Foundation

final class Pendant: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static func uuid(_ short: String) -> CBUUID { CBUUID(string: "19B100" + short + "-E8F2-537E-4F6C-D104768A1214") }
    private let service = Pendant.uuid("00")
    private let audio = Pendant.uuid("01")
    private let codec = Pendant.uuid("02")
    private let settings = Pendant.uuid("10")
    private let mute = Pendant.uuid("15")
    private var muteCharacteristic: CBCharacteristic?
    private var codecChecked = false
    private var muteChecked = false
    private var manager: CBCentralManager!
    private var devices: [UUID: CBPeripheral] = [:]
    private var connected: CBPeripheral?
    private var audioCharacteristic: CBCharacteristic?
    private let stream = OpusInput()
    private var active = true
    private var timer: Timer?
    var onDevices: ([(UUID, String)]) -> Void = { _ in }
    var onStatus: (String) -> Void = { _ in }
    var onReady: () -> Void = {}
    var onMuted: (Bool) -> Void = { _ in }
    var onSamples: ([Float]) -> Void = { _ in }
    var onError: (String) -> Void = { _ in }

    func start() {
        manager = CBCentralManager(delegate: self, queue: .main)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard active else { return }
        switch central.state {
        case .poweredOn:
            central.scanForPeripherals(withServices: [service])
            for device in central.retrieveConnectedPeripherals(withServices: [service]) { add(device) }
            onStatus(devices.isEmpty ? "Searching for a nearby pendant…" : "Choose your pendant")
        case .poweredOff: onError("Turn on Bluetooth to connect your pendant.")
        case .unauthorized: onError("Allow Talor in System Settings → Privacy & Security → Bluetooth.")
        case .unsupported: onError("Bluetooth Low Energy is unavailable on this Mac.")
        case .resetting:
            if connected != nil { onError("Bluetooth restarted. Reconnect your pendant.") }
        default: break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover device: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard active, connected == nil else { return }
        add(device)
    }

    private func add(_ device: CBPeripheral) {
        devices[device.identifier] = device
        onStatus("Choose your pendant")
        onDevices(devices.values.map { ($0.identifier, $0.name ?? "Pendant " + String($0.identifier.uuidString.suffix(4))) }
            .sorted { $0.1 < $1.1 })
    }

    func select(_ id: UUID) {
        guard active, connected == nil, let device = devices[id] else { return }
        connected = device
        manager.stopScan()
        onDevices([])
        onStatus("Connecting to pendant…")
        device.delegate = self
        manager.connect(device)
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
            self?.onError("The pendant did not finish connecting. Check its power and disconnect other recording apps.")
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect device: CBPeripheral) {
        guard active, device == connected else { return }
        device.discoverServices([service, settings])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect device: CBPeripheral, error: Error?) {
        if active { onError(error?.localizedDescription ?? "Couldn’t connect to the pendant.") }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral device: CBPeripheral, error: Error?) {
        if active { onError("Pendant disconnected. Reconnect to begin another session.") }
    }

    func peripheral(_ device: CBPeripheral, didDiscoverServices error: Error?) {
        guard active else { return }
        guard error == nil, let found = device.services?.first(where: { $0.uuid == service }) else {
            onError("The pendant’s audio service is unavailable."); return
        }
        if let controls = device.services?.first(where: { $0.uuid == settings }) {
            device.discoverCharacteristics([mute], for: controls)
        } else { muteChecked = true }
        device.discoverCharacteristics([audio, codec], for: found)
    }

    func peripheral(_ device: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard active else { return }
        if service.uuid == settings {
            guard error == nil else { onError("Couldn’t check the pendant microphone."); return }
            if let control = service.characteristics?.first(where: { $0.uuid == mute }) {
                muteCharacteristic = control
                device.readValue(for: control)
            } else { muteChecked = true; subscribeIfReady(device) }
            return
        }
        audioCharacteristic = service.characteristics?.first { $0.uuid == audio && $0.properties.contains(.notify) }
        guard error == nil, audioCharacteristic != nil, let encoding = service.characteristics?.first(where: { $0.uuid == codec }) else {
            onError("The pendant has no compatible audio stream."); return
        }
        device.readValue(for: encoding)
    }

    func peripheral(_ device: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard active else { return }
        guard error == nil, let data = characteristic.value else { onError("Couldn’t read the pendant audio stream."); return }
        if characteristic.uuid == mute {
            guard let value = data.first, value < 2 else { onError("Invalid pendant microphone state."); return }
            muteChecked = value == 0
            onMuted(!muteChecked)
            if muteChecked { subscribeIfReady(device) }
            else {
                timer?.invalidate()
                onStatus("Pendant microphone is muted")
            }
        } else if characteristic.uuid == codec {
            guard let id = data.first, [20, 21].contains(id), audioCharacteristic != nil else {
                onError("The pendant uses an unsupported audio codec."); return
            }
            codecChecked = true
            subscribeIfReady(device)
        } else if characteristic.uuid == audio, let samples = stream.accept(data) { onSamples(samples) }
    }

    private func subscribeIfReady(_ device: CBPeripheral) {
        guard codecChecked, muteChecked, let audioCharacteristic else { return }
        device.setNotifyValue(true, for: audioCharacteristic)
    }

    func unmute() {
        guard active, let connected, let muteCharacteristic else { return }
        onStatus("Enabling pendant microphone…")
        connected.writeValue(Data([0]), for: muteCharacteristic, type: .withResponse)
    }

    func peripheral(_ device: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard active, characteristic.uuid == mute else { return }
        guard error == nil else { onError("Couldn’t enable the pendant microphone."); return }
        device.readValue(for: characteristic)
    }

    func peripheral(_ device: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard active, characteristic.uuid == audio else { return }
        guard error == nil, characteristic.isNotifying else { onError("Couldn’t subscribe to pendant audio."); return }
        timer?.invalidate()
        onReady()
    }

    func stop() {
        active = false
        timer?.invalidate()
        manager?.stopScan()
        if let connected { manager?.cancelPeripheralConnection(connected) }
        manager?.delegate = nil
        connected?.delegate = nil
    }
}
