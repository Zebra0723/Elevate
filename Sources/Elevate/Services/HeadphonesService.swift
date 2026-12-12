import Foundation
import IOBluetooth

/// A pair of Bluetooth headphones (or earbuds, or a speaker) that is connected.
struct HeadphonesDevice: Equatable, Sendable {
    /// The Bluetooth address, like "AC:BF:71:12:34:56".
    let address: String
    var name: String
    /// 1 to 100, once macOS has been told it. Headphones send it a few
    /// seconds after they connect, and only if they support it.
    var battery: Int?
}

/// Watches for Bluetooth headphones connecting and disconnecting, and reads
/// their battery the way the Bluetooth menu does.
@MainActor
final class HeadphonesService: NSObject, ObservableObject {
    var onConnect: ((HeadphonesDevice) -> Void)?
    var onDisconnect: ((HeadphonesDevice) -> Void)?
    /// The battery level of a connected pair was read or changed.
    var onBattery: ((HeadphonesDevice) -> Void)?
    /// The battery dropped to 20% or 10%. Said once for each, per connection.
    var onLowBattery: ((HeadphonesDevice) -> Void)?

    /// Connected headphones by address.
    @Published private(set) var connected: [String: HeadphonesDevice] = [:]

    private var devices: [String: IOBluetoothDevice] = [:]
    private var connectNote: IOBluetoothUserNotification?
    private var disconnectNotes: [String: IOBluetoothUserNotification] = [:]
    /// The lowest warning given for each pair since it connected (20 or 10).
    private var warned: [String: Int] = [:]
    private var followTasks: [String: Task<Void, Never>] = [:]
    private var pollTask: Task<Void, Never>?
    private(set) var isRunning = false

    /// Starts watching. macOS asks once to let Elevate use Bluetooth.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        // Already connected when Elevate starts: tracked quietly, no pop-up.
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        for device in paired where device.isConnected() && Self.isHeadphones(device) {
            track(device)
        }
        connectNote = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(deviceConnected(_:device:))
        )
        pollTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(20))
            while !Task.isCancelled {
                guard let service = self else { return }
                await service.checkAll()
                try? await Task.sleep(for: .seconds(150))
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        connectNote?.unregister()
        connectNote = nil
        for note in disconnectNotes.values { note.unregister() }
        disconnectNotes = [:]
        for task in followTasks.values { task.cancel() }
        followTasks = [:]
        pollTask?.cancel()
        pollTask = nil
        devices = [:]
        connected = [:]
        warned = [:]
    }

    /// The first connected pair, for the Test button.
    var first: HeadphonesDevice? {
        connected.values.sorted { $0.name < $1.name }.first
    }

    // MARK: - Bluetooth callbacks

    @objc private func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard isRunning, Self.isHeadphones(device) else { return }
        let address = Self.address(of: device)
        // macOS also calls this for everything connected when we registered.
        guard connected[address] == nil else { return }
        track(device)
        guard var info = connected[address] else { return }
        info.battery = Self.kvcBattery(device)
        connected[address] = info
        warned[address] = nil
        if let level = info.battery {
            // The connect card already shows a low battery in red.
            warned[address] = Self.warning(at: level, after: nil)
        }
        onConnect?(info)
        follow(address)
    }

    @objc private func deviceDisconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let address = Self.address(of: device)
        note.unregister()
        disconnectNotes[address] = nil
        followTasks[address]?.cancel()
        followTasks[address] = nil
        devices[address] = nil
        warned[address] = nil
        guard let info = connected.removeValue(forKey: address) else { return }
        onDisconnect?(info)
    }

    private func track(_ device: IOBluetoothDevice) {
        let address = Self.address(of: device)
        devices[address] = device
        connected[address] = HeadphonesDevice(address: address, name: Self.name(of: device), battery: nil)
        disconnectNotes[address]?.unregister()
        disconnectNotes[address] = device.register(
            forDisconnectNotification: self,
            selector: #selector(deviceDisconnected(_:device:))
        )
    }

    // MARK: - Battery

    /// Reads the battery a few times after connecting, until macOS knows it.
    private func follow(_ address: String) {
        followTasks[address]?.cancel()
        followTasks[address] = Task { @MainActor [weak self] in
            for wait in [700, 1500, 2500, 4000, 6000, 10000] {
                try? await Task.sleep(for: .milliseconds(wait))
                guard !Task.isCancelled, let service = self else { return }
                if await service.refresh(address, announce: false) { return }
            }
        }
    }

    private func checkAll() async {
        for address in Array(connected.keys) {
            await refresh(address, announce: true)
        }
    }

    /// Reads one pair's battery; true once it is known.
    @discardableResult
    private func refresh(_ address: String, announce: Bool) async -> Bool {
        guard let info = connected[address] else { return true }
        let level = await readBattery(address: address, name: info.name)
        guard let level, var current = connected[address] else { return false }
        if current.battery != level {
            current.battery = level
            connected[address] = current
            onBattery?(current)
        }
        if level >= 30 {
            warned[address] = nil
        } else if let threshold = Self.warning(at: level, after: warned[address]) {
            warned[address] = threshold
            if announce { onLowBattery?(current) }
        }
        return true
    }

    private func readBattery(address: String, name: String) async -> Int? {
        if let device = devices[address], let level = Self.kvcBattery(device) {
            return level
        }
        return await Task.detached(priority: .utility) {
            HeadphonesService.profilerBattery(address: address, name: name)
        }.value
    }

    // MARK: - Helpers

    /// Headphones, earbuds and speakers: the "audio" class of Bluetooth
    /// device, or anything with a headphone-ish name.
    static func isHeadphones(_ device: IOBluetoothDevice) -> Bool {
        if device.deviceClassMajor == 0x04 { return true }
        return looksLikeHeadphones(device.name ?? "")
    }

    nonisolated static func looksLikeHeadphones(_ name: String) -> Bool {
        let name = name.lowercased()
        return ["bose", "headphone", "airpods", "buds", "beats", "quietcomfort", "qc ", "wh-1000", "sennheiser", "jabra"]
            .contains { name.contains($0) }
    }

    static func address(of device: IOBluetoothDevice) -> String {
        normalise(device.addressString ?? "")
    }

    static func name(of device: IOBluetoothDevice) -> String {
        let name = (device.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Headphones" : name
    }

    nonisolated static func normalise(_ address: String) -> String {
        address.uppercased().replacingOccurrences(of: "-", with: ":")
    }

    /// Which warning to give at `level` (20 or 10), if it hasn't been given.
    nonisolated static func warning(at level: Int, after last: Int?) -> Int? {
        let threshold: Int
        if level <= 10 {
            threshold = 10
        } else if level <= 20 {
            threshold = 20
        } else {
            return nil
        }
        if let last, last <= threshold { return nil }
        return threshold
    }

    /// The level macOS keeps on the device itself (the Bluetooth menu's).
    /// These are private, so each is checked before it's asked for.
    static func kvcBattery(_ device: IOBluetoothDevice) -> Int? {
        var sides: [Int] = []
        for key in ["batteryPercentSingle", "batteryPercentCombined", "batteryPercentLeft", "batteryPercentRight"] {
            guard device.responds(to: NSSelectorFromString(key)),
                  let number = device.value(forKey: key) as? NSNumber else { continue }
            let level = number.intValue
            guard (1...100).contains(level) else { continue }
            if key == "batteryPercentSingle" || key == "batteryPercentCombined" { return level }
            sides.append(level)
        }
        return sides.min()
    }

    /// The level from System Information, for when the device doesn't say.
    nonisolated static func profilerBattery(address: String, name: String) -> Int? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return parseProfiler(data, address: address, name: name)
    }

    /// Finds a connected device in `system_profiler SPBluetoothDataType -json`
    /// by address (or by name if it has none) and returns its battery.
    nonisolated static func parseProfiler(_ data: Data, address: String, name: String) -> Int? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        let wanted = normalise(address)
        for section in sections {
            guard let list = section["device_connected"] as? [[String: Any]] else { continue }
            for entry in list {
                for (entryName, value) in entry {
                    guard let info = value as? [String: Any] else { continue }
                    let entryAddress = (info["device_address"] as? String).map(normalise)
                    let matches = entryAddress == wanted || (entryAddress == nil && entryName == name)
                    if matches { return level(in: info) }
                }
            }
        }
        return nil
    }

    nonisolated static func level(in info: [String: Any]) -> Int? {
        for key in ["device_batteryLevelMain", "device_batteryLevel", "device_batteryLevelCombined"] {
            if let level = percent(info[key]) { return level }
        }
        let sides = ["device_batteryLevelLeft", "device_batteryLevelRight"].compactMap { percent(info[$0]) }
        return sides.min()
    }

    nonisolated static func percent(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            return (1...100).contains(number.intValue) ? number.intValue : nil
        }
        guard let text = value as? String else { return nil }
        let digits = String(text.filter { $0.isNumber })
        guard let level = Int(digits), (1...100).contains(level) else { return nil }
        return level
    }
}
