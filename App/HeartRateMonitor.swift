import CoreBluetooth
import HeartRateKit
import Observation

/// The Bluetooth connection to a heart rate strap: finding it, remembering it, and coming back to it.
///
/// It uses the standard Bluetooth Heart Rate Service, which the Polar H10 and most other straps offer, so it needs
/// no vendor library and no pairing in Settings. Once a strap is chosen, a connection request stays open with the
/// system, which connects whenever the strap is worn and near.
@Observable
final class HeartRateMonitor: NSObject {
    enum Connection: Equatable {
        case bluetoothOff, notAllowed, unsupported
        /// Waiting for the saved monitor to be worn and near.
        case waiting
        case connected
    }

    struct FoundMonitor: Identifiable, Equatable {
        let id: UUID
        let name: String
    }

    private(set) var connection = Connection.waiting
    private(set) var savedMonitor: FoundMonitor?
    private(set) var batteryPercent: Int?
    private(set) var isSearching = false
    private(set) var found: [FoundMonitor] = []

    /// The battery level at which to ask for a new battery.
    static let lowBatteryPercent = 20

    var hasSavedMonitor: Bool { savedMonitor != nil }

    /// Called with each packet the monitor sends, about once a second.
    @ObservationIgnored var onMeasurement: (HeartRateMeasurement) -> Void = { _ in }
    /// Called when the monitor goes out of reach.
    @ObservationIgnored var onDisconnect: () -> Void = {}

    /// Made only when it is needed, because making it is what asks for permission to use Bluetooth.
    @ObservationIgnored private var central: CBCentralManager?
    /// The peripherals found so far: Core Bluetooth forgets one that nobody holds.
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var peripheral: CBPeripheral?
    @ObservationIgnored private let defaults: UserDefaults
    #if DEBUG
    @ObservationIgnored private var isPretending = false
    #endif

    private static let savedIDKey = "monitor.id"
    private static let savedNameKey = "monitor.name"
    private static let heartRateService = CBUUID(string: "180D")
    private static let heartRateMeasurement = CBUUID(string: "2A37")
    private static let batteryService = CBUUID(string: "180F")
    private static let batteryLevel = CBUUID(string: "2A19")

    init(defaults: UserDefaults) {
        self.defaults = defaults
        super.init()
        if let id = defaults.string(forKey: Self.savedIDKey).flatMap(UUID.init(uuidString:)) {
            savedMonitor = FoundMonitor(id: id, name: defaults.string(forKey: Self.savedNameKey) ?? Self.unnamed)
        }
    }

    private static let unnamed = "Heart rate monitor"

    /// Connects to the saved monitor, if there is one.
    func start() {
        guard hasSavedMonitor else { return }
        startBluetooth()
    }

    /// Looks for monitors nearby, asking for permission to use Bluetooth the first time.
    func search() {
        found = []
        isSearching = true
        startBluetooth()
    }

    func stopSearch() {
        isSearching = false
        updateScan()
    }

    func choose(_ monitor: FoundMonitor) {
        guard let chosen = peripherals[monitor.id] else { return }
        isSearching = false
        if let peripheral, peripheral.identifier != chosen.identifier {
            central?.cancelPeripheralConnection(peripheral)
        }
        save(monitor)
        if peripheral?.identifier != chosen.identifier || connection != .connected {
            connect(to: chosen)
        }
        updateScan()
    }

    // MARK: - Connecting

    private func startBluetooth() {
        #if DEBUG
        if isPretending { return }
        #endif
        if central == nil {
            // The identifier lets iOS start the app again when the monitor comes back, if it had to close the app.
            central = CBCentralManager(delegate: self, queue: .main,
                                       options: [CBCentralManagerOptionRestoreIdentifierKey: "heart-rate-monitor"])
        } else {
            updateSearch()
        }
    }

    private func save(_ monitor: FoundMonitor) {
        savedMonitor = monitor
        defaults.set(monitor.id.uuidString, forKey: Self.savedIDKey)
        defaults.set(monitor.name, forKey: Self.savedNameKey)
    }

    /// Connects to the saved monitor once Bluetooth is on, or goes on with a connection iOS kept while the app was closed.
    private func resumeConnection() {
        guard let central, let savedMonitor,
              let known = peripheral ?? central.retrievePeripherals(withIdentifiers: [savedMonitor.id]).first else { return }
        if known.state == .connected {
            peripheral = known
            known.delegate = self
            didConnect(known)
        } else {
            connect(to: known)
        }
    }

    private func didConnect(_ peripheral: CBPeripheral) {
        connection = .connected
        peripheral.discoverServices([Self.heartRateService, Self.batteryService])
    }

    /// Drops a connection that can't deliver heart rates. Losing it is what starts a new one.
    private func startOver(with peripheral: CBPeripheral) {
        guard peripheral == self.peripheral else { return }
        central?.cancelPeripheralConnection(peripheral)
    }

    private func updateSearch() {
        guard let central, central.state == .poweredOn else { return }
        if isSearching {
            // A monitor that is already connected doesn't announce itself, so a scan alone would miss it.
            for connected in central.retrieveConnectedPeripherals(withServices: [Self.heartRateService]) {
                add(connected, name: connected.name)
            }
        }
        updateScan()
    }

    /// Whether to listen for the saved monitor by name. A new iPhone set up from the old one's backup has the saved
    /// monitor's name, but knows it by another identifier.
    private var isLookingForSavedName: Bool { hasSavedMonitor && peripheral == nil }

    private func updateScan() {
        guard let central, central.state == .poweredOn else { return }
        // Stopping first makes a new scan report the monitors that the last one already did.
        central.stopScan()
        if isSearching || isLookingForSavedName {
            central.scanForPeripherals(withServices: [Self.heartRateService])
        }
    }

    private func connect(to peripheral: CBPeripheral) {
        // Otherwise the saved monitor is connected to when Bluetooth comes on.
        guard let central, central.state == .poweredOn else { return }
        self.peripheral = peripheral
        peripheral.delegate = self
        batteryPercent = nil
        connection = .waiting
        onDisconnect()
        // The request has no time limit: it waits until the monitor is worn and near.
        central.connect(peripheral)
    }

    private func add(_ peripheral: CBPeripheral, name: String?) {
        peripherals[peripheral.identifier] = peripheral
        let monitor = FoundMonitor(id: peripheral.identifier, name: name ?? Self.unnamed)
        if let index = found.firstIndex(where: { $0.id == monitor.id }) {
            if name != nil { found[index] = monitor }
        } else {
            found.append(monitor)
        }
    }
}

// MARK: - Core Bluetooth, which calls back on the main queue

extension HeartRateMonitor: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            connection = .waiting
            resumeConnection()
            updateSearch()
        case .poweredOff, .unauthorized, .unsupported:
            forgetPeripherals()
            connection = switch central.state {
            case .unauthorized: .notAllowed
            case .unsupported: .unsupported
            default: .bluetoothOff
            }
        case .resetting, .unknown:
            // Another update follows at once.
            forgetPeripherals()
            connection = .waiting
        @unknown default:
            break
        }
    }

    /// Without Bluetooth every connection has ended, and the peripherals found so far are no longer valid.
    private func forgetPeripherals() {
        peripheral = nil
        peripherals = [:]
        found = []
        onDisconnect()
    }

    func centralManager(_ central: CBCentralManager, willRestoreState state: [String: Any]) {
        let restored = state[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        peripheral = restored.first { $0.identifier == savedMonitor?.id }
        peripheral?.delegate = self
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        if isLookingForSavedName, let name, name == savedMonitor?.name {
            save(FoundMonitor(id: peripheral.identifier, name: name))
            connect(to: peripheral)
            updateScan()
        }
        if isSearching {
            add(peripheral, name: name)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral == self.peripheral else { return }
        didConnect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?) {
        guard peripheral == self.peripheral else { return }
        connect(to: peripheral)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?) {
        guard peripheral == self.peripheral else { return }
        connect(to: peripheral)
    }
}

extension HeartRateMonitor: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        guard error == nil else { return startOver(with: peripheral) }
        for service in peripheral.services ?? [] {
            peripheral.discoverCharacteristics([Self.heartRateMeasurement, Self.batteryLevel], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        peripheral.discoverServices([Self.heartRateService, Self.batteryService])
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
        if error != nil, service.uuid == Self.heartRateService { return startOver(with: peripheral) }
        for characteristic in service.characteristics ?? [] {
            peripheral.setNotifyValue(true, for: characteristic)
            if characteristic.uuid == Self.batteryLevel {
                peripheral.readValue(for: characteristic)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: (any Error)?) {
        if error != nil, characteristic.uuid == Self.heartRateMeasurement { startOver(with: peripheral) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?) {
        guard peripheral == self.peripheral, let value = characteristic.value else { return }
        switch characteristic.uuid {
        case Self.heartRateMeasurement:
            if let measurement = HeartRateMeasurement(packet: value) { onMeasurement(measurement) }
        case Self.batteryLevel:
            if let percent = value.first { batteryPercent = Int(percent) }
        default:
            break
        }
    }
}

#if DEBUG
extension HeartRateMonitor {
    /// Puts the monitor in a state for the sample launches (`SampleLaunch`): the Simulator has no Bluetooth.
    func pretend(_ connection: Connection, saved: String? = nil, battery: Int? = nil, found names: [String] = []) {
        isPretending = true
        self.connection = connection
        savedMonitor = saved.map { FoundMonitor(id: UUID(), name: $0) }
        batteryPercent = battery
        found = names.map { FoundMonitor(id: UUID(), name: $0) }
        isSearching = saved == nil && connection == .waiting
    }
}
#endif
