import Foundation
import CoreBluetooth

/// BLE ELM327 客户端（适配 Vgate iCar Pro 2S：服务 18F0 / 通知 2AF0 / 写入 2AF1，找不到时回退到任意 notify+write 特征）
final class BleManager: NSObject, ObservableObject {
    enum LinkState: Equatable {
        case idle, scanning, connecting, discovering, ready, failed(String)
    }

    struct BleError: LocalizedError {
        let msg: String
        var errorDescription: String? { msg }
    }

    struct DiscoveredDevice: Identifiable, Equatable {
        let id: UUID
        let name: String
        let rssi: Int
    }

    @Published private(set) var state: LinkState = .idle
    @Published private(set) var deviceName = ""
    @Published private(set) var devices: [DiscoveredDevice] = []
    @Published private(set) var isScanning = false
    @Published private(set) var bluetoothState: CBManagerState = .unknown

    private let serviceUUID = CBUUID(string: "18F0")
    private let notifyUUID = CBUUID(string: "2AF0")
    private let writeUUID = CBUUID(string: "2AF1")
    private let nameHints = ["vlink", "v-link", "vgate", "icar", "i-car", "vlinker", "obd", "elm", "ios-vlink"]

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var notifyChar: CBCharacteristic?
    private var writeChar: CBCharacteristic?
    private var scanTimeout: DispatchWorkItem?
    private var cmdTimeout: DispatchWorkItem?
    private var rxBuf = ""
    private var pendingCompletion: ((Result<String, Error>) -> Void)?
    private var connectCompletion: ((Result<String, Error>) -> Void)?
    private var autoConnectOnDiscover = false
    var onUnexpectedDisconnect: (() -> Void)?

    // MARK: - 对外接口

    /// 自动扫描并连接第一个匹配的 OBD 适配器（启动自动连接 / 断线重连用）
    func autoConnect(completion: @escaping (Result<String, Error>) -> Void) {
        disconnect()
        connectCompletion = completion
        autoConnectOnDiscover = true
        state = .scanning
        devices = []
        peripherals = [:]
        ensureCentral()
        if let c = central, c.state == .poweredOn {
            startScanInternal()
        } else if let c = central, c.state == .unauthorized || c.state == .poweredOff || c.state == .unsupported {
            failConnect("蓝牙不可用（请在系统设置中打开蓝牙并允许本 App 使用蓝牙）")
        }
    }

    /// 扫描设备列表（连接页用，不自动连接）
    func scan() {
        disconnect()
        autoConnectOnDiscover = false
        devices = []
        peripherals = [:]
        state = .scanning
        ensureCentral()
        if let c = central, c.state == .poweredOn {
            startScanInternal()
        } else if let c = central, c.state == .unauthorized || c.state == .poweredOff || c.state == .unsupported {
            failConnect("蓝牙不可用（请在系统设置中打开蓝牙并允许本 App 使用蓝牙）")
        }
    }

    func stopScan() {
        scanTimeout?.cancel(); scanTimeout = nil
        central?.stopScan()
        isScanning = false
        if state == .scanning {
            state = .idle
            if let cb = connectCompletion {
                connectCompletion = nil
                cb(.failure(BleError(msg: "已取消扫描")))
            }
        }
    }

    /// 连接扫描列表中的指定设备
    func connect(device: DiscoveredDevice, completion: @escaping (Result<String, Error>) -> Void) {
        scanTimeout?.cancel(); scanTimeout = nil
        central?.stopScan()
        isScanning = false
        guard let p = peripherals[device.id] else {
            completion(.failure(BleError(msg: "设备已不可用，请重新扫描")))
            return
        }
        connectCompletion = completion
        autoConnectOnDiscover = false
        deviceName = device.name
        peripheral = p
        p.delegate = self
        state = .connecting
        central?.connect(p, options: nil)
    }

    func disconnect() {
        scanTimeout?.cancel(); scanTimeout = nil
        cmdTimeout?.cancel(); cmdTimeout = nil
        if let c = pendingCompletion {
            pendingCompletion = nil
            c(.failure(BleError(msg: "已断开")))
        }
        connectCompletion = nil
        autoConnectOnDiscover = false
        if let c = central { c.stopScan() }
        if let p = peripheral { central?.cancelPeripheralConnection(p) }
        peripheral = nil
        notifyChar = nil
        writeChar = nil
        rxBuf = ""
        isScanning = false
        state = .idle
    }

    func command(_ cmd: String, timeout: TimeInterval = 2.5) async throws -> String {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
            DispatchQueue.main.async {
                self.send(cmd, timeout: timeout) { result in
                    switch result {
                    case .success(let s): cont.resume(returning: s)
                    case .failure(let e): cont.resume(throwing: e)
                    }
                }
            }
        }
    }

    // MARK: - 内部

    private func ensureCentral() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    private func startScanInternal() {
        guard let central = central, central.state == .poweredOn else { return }
        isScanning = true
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scanTimeout?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.state == .scanning else { return }
            if self.autoConnectOnDiscover {
                self.failConnect("未找到 OBD 适配器（确认 iCar Pro 2S 已插好、车辆通电、手机蓝牙已打开）")
            } else {
                central.stopScan()
                self.isScanning = false
                self.state = .idle
            }
        }
        scanTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    }

    private func send(_ cmd: String, timeout: TimeInterval, completion: @escaping (Result<String, Error>) -> Void) {
        guard let p = peripheral, let w = writeChar, state == .ready else {
            completion(.failure(BleError(msg: "未连接 OBD")))
            return
        }
        if pendingCompletion != nil {
            completion(.failure(BleError(msg: "上一条命令未完成")))
            return
        }
        pendingCompletion = completion
        rxBuf = ""
        let data = (cmd + "\r").data(using: .ascii) ?? Data()
        p.writeValue(data, for: w, type: .withResponse)
        cmdTimeout?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, let c = self.pendingCompletion else { return }
            self.pendingCompletion = nil
            c(.failure(BleError(msg: "命令超时: " + cmd)))
        }
        cmdTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: work)
    }

    private func failConnect(_ msg: String) {
        scanTimeout?.cancel(); scanTimeout = nil
        central?.stopScan()
        isScanning = false
        if let p = peripheral { central?.cancelPeripheralConnection(p) }
        peripheral = nil
        notifyChar = nil
        writeChar = nil
        rxBuf = ""
        state = .failed(msg)
        let cb = connectCompletion
        connectCompletion = nil
        autoConnectOnDiscover = false
        cb?(.failure(BleError(msg: msg)))
    }
}

// MARK: - CBCentralManagerDelegate

extension BleManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        switch central.state {
        case .poweredOn:
            if state == .scanning && !isScanning { startScanInternal() }
        case .unauthorized, .poweredOff, .unsupported:
            if state == .scanning || connectCompletion != nil {
                failConnect("蓝牙不可用（请在系统设置中打开蓝牙并允许本 App 使用蓝牙）")
            }
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard state == .scanning else { return }
        let advName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        let name = ((peripheral.name ?? "") + " " + advName).lowercased()
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let nameHit = nameHints.contains { name.contains($0) }
        let svcHit = services.contains(serviceUUID)
        guard nameHit || svcHit else { return }

        let disp = (peripheral.name ?? advName).isEmpty ? "OBD" : (peripheral.name ?? advName)
        let rssi = RSSI.intValue
        peripherals[peripheral.identifier] = peripheral
        if let idx = devices.firstIndex(where: { $0.id == peripheral.identifier }) {
            devices[idx] = DiscoveredDevice(id: peripheral.identifier, name: disp, rssi: rssi)
        } else {
            devices.append(DiscoveredDevice(id: peripheral.identifier, name: disp, rssi: rssi))
        }

        if autoConnectOnDiscover {
            scanTimeout?.cancel(); scanTimeout = nil
            central.stopScan()
            isScanning = false
            self.peripheral = peripheral
            deviceName = disp
            state = .connecting
            central.connect(peripheral, options: nil)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        state = .discovering
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        failConnect("连接失败：" + (error?.localizedDescription ?? "未知错误"))
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let wasReady = (state == .ready)
        self.peripheral = nil
        notifyChar = nil
        writeChar = nil
        rxBuf = ""
        if let c = pendingCompletion {
            pendingCompletion = nil
            c(.failure(BleError(msg: "连接已断开")))
        }
        if wasReady {
            state = .failed("连接已断开")
            onUnexpectedDisconnect?()
        } else if let cb = connectCompletion {
            connectCompletion = nil
            state = .failed("连接已断开")
            cb(.failure(BleError(msg: "连接已断开")))
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BleManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let e = error { failConnect("发现服务失败：" + e.localizedDescription); return }
        guard let services = peripheral.services, !services.isEmpty else {
            failConnect("该设备没有可用 GATT 服务")
            return
        }
        // 优先 18F0，其余服务也一并探测作为回退
        let ordered = services.filter { $0.uuid == serviceUUID } + services.filter { $0.uuid != serviceUUID }
        for s in ordered {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }
        for c in chars {
            if c.uuid == notifyUUID { notifyChar = c }
            if c.uuid == writeUUID { writeChar = c }
        }
        if notifyChar == nil, let c = chars.first(where: { $0.properties.contains(.notify) || $0.properties.contains(.indicate) }) {
            notifyChar = c
        }
        if writeChar == nil, let c = chars.first(where: { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }) {
            writeChar = c
        }
        if let n = notifyChar, writeChar != nil, state == .discovering {
            if n.isNotifying {
                ready()
            } else {
                peripheral.setNotifyValue(true, for: n)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let e = error { failConnect("开启通知失败：" + e.localizedDescription); return }
        if characteristic.isNotifying, writeChar != nil, state == .discovering {
            ready()
        }
    }

    private func ready() {
        state = .ready
        let cb = connectCompletion
        connectCompletion = nil
        autoConnectOnDiscover = false
        cb?(.success(deviceName))
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let e = error, let c = pendingCompletion {
            pendingCompletion = nil
            c(.failure(BleError(msg: "写入失败：" + e.localizedDescription)))
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        let chunk = String(data: data, encoding: .ascii) ?? String(decoding: data, as: UTF8.self)
        rxBuf += chunk
        if rxBuf.contains(">") {
            cmdTimeout?.cancel(); cmdTimeout = nil
            let c = pendingCompletion
            pendingCompletion = nil
            let resp = rxBuf.replacingOccurrences(of: ">", with: "")
            rxBuf = ""
            c?(.success(resp))
        }
    }
}
