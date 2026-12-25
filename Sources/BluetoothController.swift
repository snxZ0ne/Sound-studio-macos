import Foundation
import IOBluetooth

final class BluetoothController {
    private var deviceMap: [String: IOBluetoothDevice] = [:]

    func fetchPairedDevices() -> [BluetoothDeviceInfo] {
        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return []
        }

        var list: [BluetoothDeviceInfo] = []
        var nextMap: [String: IOBluetoothDevice] = [:]

        for dev in paired {
            guard let addr = dev.addressString else { continue }
            let name = dev.name ?? "Bluetooth Device"
            let connected = dev.isConnected()
            let isBoat = BoatBrandMatcher.isBoat(name)
            let isAudio = BoatBrandMatcher.isAudioLike(name)

            nextMap[addr] = dev
            list.append(BluetoothDeviceInfo(
                id: addr,
                name: name,
                isConnected: connected,
                isBoat: isBoat,
                isAudioLike: isAudio,
                batteryHint: nil
            ))
        }

        deviceMap = nextMap

        // Sort: boAt first, then audio-like, then connected, then name
        return list.sorted { lhs, rhs in
            if lhs.isBoat != rhs.isBoat { return lhs.isBoat }
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            if lhs.isAudioLike != rhs.isAudioLike { return lhs.isAudioLike }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func connect(address: String, completion: @escaping (Bool, String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let dev = self?.deviceMap[address] ?? IOBluetoothDevice(addressString: address) else {
                DispatchQueue.main.async { completion(false, "Bluetooth device nahi mila.") }
                return
            }
            if dev.isConnected() {
                DispatchQueue.main.async { completion(true, "\(dev.name ?? "Speaker") already connected hai.") }
                return
            }
            let result = dev.openConnection()
            let name = dev.name ?? "Speaker"
            DispatchQueue.main.async {
                if result == kIOReturnSuccess {
                    completion(true, "\(name) connected!")
                } else {
                    completion(false, "\(name) connect nahi ho paya (check speaker is ON & in range).")
                }
            }
        }
    }

    func disconnect(address: String, completion: @escaping (Bool, String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let dev = self?.deviceMap[address] ?? IOBluetoothDevice(addressString: address) else {
                DispatchQueue.main.async { completion(false, "Bluetooth device nahi mila.") }
                return
            }
            let result = dev.closeConnection()
            let name = dev.name ?? "Speaker"
            DispatchQueue.main.async {
                if result == kIOReturnSuccess {
                    completion(true, "\(name) disconnected.")
                } else {
                    completion(false, "\(name) disconnect nahi ho paya.")
                }
            }
        }
    }
}
