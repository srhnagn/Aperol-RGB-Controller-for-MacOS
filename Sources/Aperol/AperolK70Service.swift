// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Aperol

import AppKit
import Foundation
@preconcurrency import IOKit
@preconcurrency import IOKit.hid
import SwiftUI

/// Native macOS IOKit USB HID controller for Corsair K70 RGB MK.2 with iCUE 4.33.138 NXP protocol parity.
/// Zero root privileges, zero background daemons, and 0 MB residual RAM when quit.
@MainActor
public final class AperolK70Service: ObservableObject {
    public static let shared = AperolK70Service()

    public static let corsairVendorID: Int = 0x1B1C
    public static let supportedProductIDs: Set<Int> = [
        0x1B49, // K70 RGB MK.2
        0x1B6B, // K70 RGB MK.2 Low Profile
        0x1B55, // K70 RGB MK.2 SE / LP Variant
        0x1B38, // K70 LUX RGB
        0x1B13, // K70 RGB (Legacy)
        0x1B33, // K95 Platinum
        0x1B36  // K68 RGB
    ]

    public static let maxOnboardSlots: Int = 3

    // MARK: - Published State

    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var deviceName: String = "Corsair K70 RGB MK.2"
    @Published public private(set) var deviceInfo: NxpDeviceInfo?

    @Published public var activeSlot: Int = 1 {
        didSet {
            let clamped = max(1, min(3, activeSlot))
            if activeSlot != clamped {
                activeSlot = clamped
                return
            }
            UserDefaults.standard.set(activeSlot, forKey: "AperolActiveSlot_v2")
        }
    }

    @Published public var slots: [Int: HardwareSlotProfile] = [:] {
        didSet { saveSlotsCache() }
    }

    @Published public var hardwareBrightness: NxpHardwareBrightness = .high {
        didSet {
            UserDefaults.standard.set(hardwareBrightness.rawValue, forKey: "AperolHardwareBrightness_v2")
        }
    }

    @Published public var pollingRate: NxpPollingRate = .hz1000
    @Published public var layoutOverride: NxpHardwareLayout? = nil {
        didSet {
            if let layoutOverride {
                UserDefaults.standard.set(Int(layoutOverride.rawValue), forKey: "AperolLayoutOverride_v2")
            } else {
                UserDefaults.standard.removeObject(forKey: "AperolLayoutOverride_v2")
            }
        }
    }

    @Published public var presets: [ColorPreset] = []
    @Published public var hoveredPresetId: UUID? = nil
    @Published public var editingPresetId: UUID? = nil

    @Published public private(set) var isBusy: Bool = false
    @Published public private(set) var operationProgress: Double = 0.0
    @Published public var statusMessage: String?
    @Published public private(set) var isStreaming: Bool = false
    @Published public var copiedHex: Bool = false

    @Published public var profileSwitchIndicatorColor: RGBColor = .aperolOrange {
        didSet {
            UserDefaults.standard.set(profileSwitchIndicatorColor.hexString, forKey: "AperolSwitchIndicatorHex_v2")
        }
    }
    @Published public var profileSwitchIndicatorSeconds: Int = 2 {
        didSet {
            UserDefaults.standard.set(profileSwitchIndicatorSeconds, forKey: "AperolSwitchIndicatorSec_v2")
        }
    }

    // MARK: - Private State

    private var hidManager: IOHIDManager?
    private var connectedDevice: IOHIDDevice? // 0xFFC2:0x0004
    private let hardwareQueue = DispatchQueue(label: "com.aperol.k70.hardware-flash", qos: .userInitiated)
    private var isSoftwareInitialized: Bool = false
    private var lastStreamTime: Date = Date.distantPast
    private var lastSentPlanar: (r: [UInt8], g: [UInt8], b: [UInt8])?

    private init() {
        loadSettings()
        loadPresets()
        loadSlotsCache()
        setupHIDManager()
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.releaseToHardwareMode()
            }
        }
    }

    // MARK: - Computed Helpers

    public var currentSlotProfile: HardwareSlotProfile {
        get {
            slots[activeSlot] ?? HardwareSlotProfile.defaultSlot(activeSlot, primaryColor: .aperolOrange)
        }
        set {
            var updated = newValue
            updated.slot = activeSlot
            slots[activeSlot] = updated
        }
    }

    public var effectiveLayout: NxpHardwareLayout {
        layoutOverride ?? deviceInfo?.layout ?? .us
    }

    public var currentHexColor: String {
        currentSlotProfile.lighting.primaryColor.hexString
    }

    // MARK: - Local Settings & Presets Persistence

    private func loadSettings() {
        let defaults = UserDefaults.standard
        if let savedSlot = defaults.object(forKey: "AperolActiveSlot_v2") as? Int, (1...3).contains(savedSlot) {
            self.activeSlot = savedSlot
        } else if let legacySlot = defaults.object(forKey: "AperolActiveSlot_v1") as? Int, (1...3).contains(legacySlot) {
            self.activeSlot = legacySlot
        } else {
            self.activeSlot = 1
        }

        if let rawBright = defaults.object(forKey: "AperolHardwareBrightness_v2") as? Int,
           let parsed = NxpHardwareBrightness(rawValue: UInt8(clamping: rawBright)) {
            self.hardwareBrightness = parsed
        }

        if let rawLayout = defaults.object(forKey: "AperolLayoutOverride_v2") as? Int,
           let parsedLayout = NxpHardwareLayout(rawValue: UInt8(clamping: rawLayout)) {
            self.layoutOverride = parsedLayout
        }

        if let hex = defaults.string(forKey: "AperolSwitchIndicatorHex_v2"),
           let col = RGBColor(hex: hex) {
            self.profileSwitchIndicatorColor = col
        }
        let sec = defaults.integer(forKey: "AperolSwitchIndicatorSec_v2")
        if (1...10).contains(sec) {
            self.profileSwitchIndicatorSeconds = sec
        }
    }

    private func loadPresets() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "AperolColorPresets_v3"),
           let decoded = try? JSONDecoder().decode([ColorPreset].self, from: data),
           !decoded.isEmpty {
            self.presets = decoded
        } else {
            self.presets = [
                ColorPreset(name: "Aperol Spritz", red: 242.0 / 255.0, green: 101.0 / 255.0, blue: 34.0 / 255.0),
                ColorPreset(name: "Pure Carmine", red: 1.0, green: 0.10, blue: 0.10),
                ColorPreset(name: "Night Vision", red: 70.0 / 255.0, green: 1.0, blue: 0.0),
                ColorPreset(name: "Ice Glacier", red: 154.0 / 255.0, green: 220.0 / 255.0, blue: 231.0 / 255.0),
                ColorPreset(name: "Amber Warmth", red: 1.0, green: 150.0 / 255.0, blue: 0.0),
                ColorPreset(name: "Deep Cyan", red: 0.0, green: 200.0 / 255.0, blue: 1.0),
                ColorPreset(name: "Obsidian Dim", red: 40.0 / 255.0, green: 40.0 / 255.0, blue: 45.0 / 255.0),
                ColorPreset(name: "Stealth (Off)", red: 0.0, green: 0.0, blue: 0.0)
            ]
            savePresets()
        }
    }

    public func savePresets() {
        if let encoded = try? JSONEncoder().encode(presets) {
            UserDefaults.standard.set(encoded, forKey: "AperolColorPresets_v3")
        }
    }

    public func addCurrentColorAsPreset(named: String? = nil) {
        let col = currentSlotProfile.lighting.primaryColor
        let name = named ?? "Custom \(col.hexString)"
        presets.append(
            ColorPreset(
                name: name,
                red: Double(col.r) / 255.0,
                green: Double(col.g) / 255.0,
                blue: Double(col.b) / 255.0
            )
        )
        savePresets()
        statusMessage = "Added preset: \(name)"
    }

    public func renamePreset(id: UUID, name: String) {
        guard let i = presets.firstIndex(where: { $0.id == id }) else { return }
        presets[i].name = name
        savePresets()
    }

    public func deletePreset(id: UUID) {
        presets.removeAll { $0.id == id }
        savePresets()
    }

    public func restoreDefaultPresets() {
        UserDefaults.standard.removeObject(forKey: "AperolColorPresets_v3")
        loadPresets()
    }

    private func loadSlotsCache() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "AperolSlotsCache_v2"),
           let decoded = try? JSONDecoder().decode([Int: HardwareSlotProfile].self, from: data),
           !decoded.isEmpty {
            self.slots = decoded
        } else {
            self.slots = [
                1: HardwareSlotProfile.defaultSlot(1, primaryColor: .pureRed),
                2: HardwareSlotProfile.defaultSlot(2, primaryColor: .aperolOrange),
                3: HardwareSlotProfile.defaultSlot(3, primaryColor: .deepCyan)
            ]
            saveSlotsCache()
        }
    }

    private func saveSlotsCache() {
        if let encoded = try? JSONEncoder().encode(slots) {
            UserDefaults.standard.set(encoded, forKey: "AperolSlotsCache_v2")
        }
    }

    // MARK: - Live Editing Mutators

    public func updateActiveLighting(_ mutate: (inout HardwareLightingConfig) -> Void) {
        var profile = currentSlotProfile
        mutate(&profile.lighting)
        profile.loadedFromKeyboard = false
        currentSlotProfile = profile
        if profile.lighting.mode == .staticLighting {
            previewCurrentSlotLive()
        } else {
            statusMessage = "\(profile.lighting.mode.displayName) — click Save Slot \(activeSlot) to run on MCU"
        }
    }

    public func updateActiveTopButtons(_ mutate: (inout TopButtonColors) -> Void) {
        var profile = currentSlotProfile
        mutate(&profile.topButtons)
        profile.loadedFromKeyboard = false
        currentSlotProfile = profile
        if profile.lighting.mode == .staticLighting {
            previewCurrentSlotLive()
        } else if let device = connectedDevice, !isBusy {
            let resolved = profile.topButtons.resolved(primary: profile.lighting.primaryColor)
            let slot = activeSlot
            hardwareQueue.async {
                _ = Self.sendReport(NxpProtocol.winLockColorPacket(slot: slot, locked: false, color: resolved.winLockUnlocked), to: device)
                _ = Self.sendReport(NxpProtocol.winLockColorPacket(slot: slot, locked: true, color: resolved.winLockLocked), to: device)
            }
            statusMessage = "Updated top button colors — Save Slot \(activeSlot) to persist"
        }
    }

    public func updateActiveSlotName(_ newName: String) {
        var profile = currentSlotProfile
        profile.name = newName
        profile.loadedFromKeyboard = false
        currentSlotProfile = profile
    }

    public func paintLed(id: String, color: RGBColor, commitPreview: Bool = true) {
        var profile = currentSlotProfile
        profile.lighting.mode = .staticLighting
        profile.lighting.isPerKeyCustom = true
        profile.lighting.perKeyColors[id] = color
        profile.loadedFromKeyboard = false
        currentSlotProfile = profile
        if commitPreview {
            previewCurrentSlotLive()
        }
    }

    public func paintZone(_ zone: K70Zone, color: RGBColor) {
        if zone == .all {
            fillAllUniform(color: color)
            return
        }
        var profile = currentSlotProfile
        profile.lighting.mode = .staticLighting
        if zone == .topButtons {
            profile.topButtons.autoSync = false
            profile.topButtons.profile = color
            profile.topButtons.brightness = color
            profile.topButtons.winLockLocked = color
            profile.topButtons.winLockUnlocked = color
        } else {
            profile.lighting.isPerKeyCustom = true
            for id in K70KeyMap.ids(in: zone) {
                if let led = K70KeyMap.byId[id], !led.isProtected {
                    profile.lighting.perKeyColors[id] = color
                }
            }
        }
        profile.loadedFromKeyboard = false
        currentSlotProfile = profile
        previewCurrentSlotLive()
    }

    public func fillAllUniform(color: RGBColor) {
        var profile = currentSlotProfile
        profile.lighting.mode = .staticLighting
        profile.lighting.primaryColor = color
        profile.lighting.isPerKeyCustom = false
        profile.lighting.perKeyColors.removeAll()
        if profile.topButtons.autoSync {
            profile.topButtons = TopButtonColors(
                autoSync: true,
                profile: color,
                brightness: color,
                winLockLocked: color,
                winLockUnlocked: color
            )
        }
        profile.loadedFromKeyboard = false
        currentSlotProfile = profile
        previewCurrentSlotLive()
    }

    // MARK: - HID Discovery (0xFFC2:0x0004 Feature Report Interface)

    private func isOutLightingInterface(_ device: IOHIDDevice) -> Bool {
        let usagePage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? 0
        let usage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? Int ?? 0
        let maxOut = IOHIDDeviceGetProperty(device, kIOHIDMaxOutputReportSizeKey as CFString) as? Int ?? 0
        let maxFeat = IOHIDDeviceGetProperty(device, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int ?? 0
        if usagePage == 0xFFC2 {
            return usage == 0x0004 || (usage == 0x0002 && (maxOut >= 64 || maxFeat >= 64))
        }
        return false
    }

    private func setupHIDManager() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.hidManager = manager

        let matchingCriteria: [String: Any] = [
            kIOHIDVendorIDKey: Self.corsairVendorID
        ]
        IOHIDManagerSetDeviceMatching(manager, matchingCriteria as CFDictionary)

        let matchingCallback: IOHIDDeviceCallback = { context, _, _, device in
            guard let context else { return }
            let service = Unmanaged<AperolK70Service>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                service.deviceAttached(device)
            }
        }

        let removalCallback: IOHIDDeviceCallback = { context, _, _, device in
            guard let context else { return }
            let service = Unmanaged<AperolK70Service>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                service.deviceDetached(device)
            }
        }

        let unsafeContext = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, matchingCallback, unsafeContext)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, removalCallback, unsafeContext)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let openStatus = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if openStatus == kIOReturnSuccess {
            if let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> {
                for dev in devices {
                    deviceAttached(dev)
                }
            }
        }
    }

    private func deviceAttached(_ device: IOHIDDevice) {
        guard let productID = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int,
              Self.supportedProductIDs.contains(productID) else {
            return
        }
        guard isOutLightingInterface(device) else { return }

        if let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String {
            deviceName = name
        }

        self.connectedDevice = device
        self.isConnected = true
        self.isSoftwareInitialized = false
        self.lastSentPlanar = nil
        self.statusMessage = "Connected: \(deviceName) — reading onboard profiles..."
        syncFromKeyboard()
    }

    private func deviceDetached(_ device: IOHIDDevice) {
        if connectedDevice == device {
            connectedDevice = nil
            isConnected = false
            isSoftwareInitialized = false
            isStreaming = false
            lastSentPlanar = nil
            deviceInfo = nil
            statusMessage = "Device disconnected"
        }
    }

    // MARK: - Synchronous IOKit NXP Transport

    @discardableResult
    nonisolated private static func sendReport(_ bytes: [UInt8], to device: IOHIDDevice) -> Bool {
        let pkt = NxpProtocol.padReport(bytes)
        let kr = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0, pkt, 64)
        if kr == kIOReturnSuccess {
            return true
        }
        return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, pkt, 64) == kIOReturnSuccess
    }

    nonisolated private static func queryReport(
        _ request: [UInt8],
        from device: IOHIDDevice,
        settleUs: useconds_t = 12000
    ) -> [UInt8]? {
        guard sendReport(request, to: device) else { return nil }
        usleep(settleUs)
        var resp = [UInt8](repeating: 0, count: 64)
        var len = 64
        let kr = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, &resp, &len)
        guard kr == kIOReturnSuccess else { return nil }
        return resp
    }

    nonisolated private static func pollOperationStatus(
        dev: IOHIDDevice,
        timeoutMs: Int = 4000
    ) -> (st: UInt8, err: UInt8) {
        usleep(20000)
        let start = Date()
        while Date().timeIntervalSince(start) * 1000.0 < Double(timeoutMs) {
            if let resp = queryReport(NxpProtocol.operationStatusRequestPacket(), from: dev, settleUs: 10000) {
                let st = resp[4]
                let err = resp[5]
                if st != 0x01 && st != 0xFE {
                    return (st, err)
                }
            }
            usleep(30000)
        }
        return (0xFE, 0xFE)
    }

    nonisolated private static func queryMaxBufferSize(dev: IOHIDDevice) -> Int {
        guard let resp = queryReport(NxpProtocol.maxBufferSizeRequestPacket(), from: dev) else {
            return 300
        }
        return NxpProtocol.parseMaxBufferSize(resp)
    }

    nonisolated private static func queryProfileGuidList(dev: IOHIDDevice) -> [(guid: [UInt8], hwId: [UInt8])] {
        guard let resp = queryReport(NxpProtocol.profileGuidListRequestPacket(), from: dev) else {
            return []
        }
        return NxpProtocol.parseProfileGuidList(resp)
    }

    nonisolated private static func closeFile(dev: IOHIDDevice) {
        _ = sendReport(NxpProtocol.closeFilePacket(), to: dev)
        _ = pollOperationStatus(dev: dev, timeoutMs: 3000)
    }

    @discardableResult
    nonisolated private static func commitFlash(dev: IOHIDDevice) -> Bool {
        guard sendReport(NxpProtocol.commitFlashPacket(), to: dev) else { return false }
        let res = pollOperationStatus(dev: dev, timeoutMs: 6000)
        return res.st == 0x00 || res.st == 0x04
    }

    @discardableResult
    nonisolated private static func commitProfileInfo(
        slot0Based: UInt8,
        guid: [UInt8],
        hwId: [UInt8],
        dev: IOHIDDevice
    ) -> Bool {
        let pkt = NxpProtocol.commitProfileInfoPacket(slot0Based: slot0Based, guid: guid, hwId: hwId)
        for _ in 1...5 {
            guard sendReport(pkt, to: dev) else { return false }
            let res = pollOperationStatus(dev: dev, timeoutMs: 3000)
            if res.st == 0x00 || res.st == 0x04 {
                return true
            }
            if res.st == 0x0C {
                _ = commitFlash(dev: dev)
            } else {
                usleep(150000)
            }
        }
        return false
    }

    nonisolated private static func openFileForWrite(
        name: String,
        dev: IOHIDDevice,
        timeoutMs: Int = 8000
    ) -> Bool {
        let openPkt = NxpProtocol.openWritePacket(filename: name)
        let start = Date()
        while Date().timeIntervalSince(start) * 1000.0 < Double(timeoutMs) {
            guard sendReport(openPkt, to: dev) else {
                usleep(150000)
                continue
            }
            let res = pollOperationStatus(dev: dev, timeoutMs: 3500)
            if res.st == 0x00 || res.st == 0x04 {
                return true
            }
            if res.st == 0x03 {
                closeFile(dev: dev)
            } else if res.st == 0x0C || res.st == 0x0D {
                usleep(300000)
            } else {
                usleep(150000)
            }
        }
        return false
    }

    nonisolated private static func writeFile(
        name: String,
        data: [UInt8],
        maxBufferSize: Int,
        dev: IOHIDDevice
    ) -> Bool {
        guard openFileForWrite(name: name, dev: dev) else { return false }
        let chunkLimit = max(60, min(1024, maxBufferSize))
        var offset = 0
        while offset < data.count {
            let batchLen = min(chunkLimit, data.count - offset)
            let batch = data[offset..<(offset + batchLen)]
            let pkts = (batchLen + 59) / 60
            for p in 1...pkts {
                let s = offset + (p - 1) * 60
                let e = min(s + 60, offset + batchLen)
                let pkt = NxpProtocol.writeBufferPacket(packetIndex1Based: UInt8(p), payload: batch[s..<e])
                guard sendReport(pkt, to: dev) else {
                    closeFile(dev: dev)
                    return false
                }
                usleep(2000)
            }

            var flushed = false
            for _ in 0..<3 {
                guard sendReport(NxpProtocol.flushWriteChunkPacket(), to: dev) else {
                    closeFile(dev: dev)
                    return false
                }
                let res = pollOperationStatus(dev: dev, timeoutMs: 2500)
                if res.st == 0x00 || res.st == 0x04 {
                    flushed = true
                    break
                }
                usleep(100000)
            }
            guard flushed else {
                closeFile(dev: dev)
                return false
            }
            offset += batchLen
        }
        closeFile(dev: dev)
        return true
    }

    nonisolated private static func readFile(
        name: String,
        maxBufferSize: Int,
        dev: IOHIDDevice
    ) -> [UInt8]? {
        guard sendReport(NxpProtocol.openReadPacket(filename: name), to: dev) else { return nil }
        let openRes = pollOperationStatus(dev: dev, timeoutMs: 2000)
        guard openRes.st == 0x00 || openRes.st == 0x04 else {
            closeFile(dev: dev)
            return nil
        }

        guard let sizeResp = queryReport(NxpProtocol.currentFileSizeRequestPacket(), from: dev),
              let totalSize = NxpProtocol.parseCurrentFileSize(sizeResp) else {
            closeFile(dev: dev)
            return nil
        }

        let chunkLimit = max(60, min(1024, maxBufferSize))
        var output: [UInt8] = []
        output.reserveCapacity(totalSize)

        while output.count < totalSize {
            guard sendReport(NxpProtocol.loadReadChunkPacket(), to: dev) else {
                closeFile(dev: dev)
                return nil
            }
            let loadRes = pollOperationStatus(dev: dev, timeoutMs: 2500)
            guard loadRes.st == 0x00 || loadRes.st == 0x04 else {
                closeFile(dev: dev)
                return nil
            }

            let remaining = totalSize - output.count
            let batchLen = min(chunkLimit, remaining)
            let pkts = (batchLen + 59) / 60
            var batchRead = 0
            for p in 1...pkts {
                let pktLen = min(60, batchLen - batchRead)
                guard let bufResp = queryReport(
                    NxpProtocol.readBufferPacket(packetIndex1Based: UInt8(p), length: UInt8(pktLen)),
                    from: dev,
                    settleUs: 4000
                ) else {
                    closeFile(dev: dev)
                    return nil
                }
                output.append(contentsOf: bufResp[4..<(4 + pktLen)])
                batchRead += pktLen
            }
        }

        closeFile(dev: dev)
        return output
    }

    // MARK: - Flash Readback (On Connect / Sync)

    public func syncFromKeyboard() {
        guard let device = connectedDevice, !isBusy else { return }
        isBusy = true
        operationProgress = 0.05
        statusMessage = "Reading device info & onboard slots..."

        let currentCache = self.slots
        let targetActiveSlot = self.activeSlot

        hardwareQueue.async { [weak self] in
            // Always keep WinLock disabled on macOS
            _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)

            let infoResp = Self.queryReport(NxpProtocol.deviceInfoRequestPacket(), from: device)
            let parsedInfo = infoResp.flatMap { NxpProtocol.parseDeviceInfo($0) }

            let maxBuf = Self.queryMaxBufferSize(dev: device)
            let guidList = Self.queryProfileGuidList(dev: device)

            var syncedSlots = currentCache
            var loadedCount = 0

            for slotNum in 1...3 {
                let slotIdx = UInt8(slotNum - 1)
                _ = Self.sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: slotIdx), to: device)
                usleep(40000)

                var slotFiles: [String: [UInt8]] = [:]
                if let profileI = Self.readFile(name: "PROFILE.I", maxBufferSize: maxBuf, dev: device) {
                    slotFiles["PROFILE.I"] = profileI
                }
                if let cntData = Self.readFile(name: "lghtcnt.cnt", maxBufferSize: maxBuf, dev: device) {
                    slotFiles["lghtcnt.cnt"] = cntData
                    let count = cntData.count >= 4 ? max(1, min(8, Int(cntData[0]))) : 1
                    for layer in 0..<count {
                        let prefix = String(format: "lght_%02d", layer)
                        if let d = Self.readFile(name: "\(prefix).d", maxBufferSize: maxBuf, dev: device) {
                            slotFiles["\(prefix).d"] = d
                        }
                        if let k = Self.readFile(name: "\(prefix).k", maxBufferSize: maxBuf, dev: device) {
                            slotFiles["\(prefix).k"] = k
                        }
                        if let r = Self.readFile(name: "\(prefix).r", maxBufferSize: maxBuf, dev: device) {
                            slotFiles["\(prefix).r"] = r
                        }
                    }
                }

                let cached = syncedSlots[slotNum] ?? HardwareSlotProfile.defaultSlot(slotNum, primaryColor: .aperolOrange)
                let parsedI = slotFiles["PROFILE.I"].flatMap { NxpProtocol.parseProfileI($0) }
                let parsedLighting = NxpProtocol.parseLightingFiles(slotFiles, fallbackPrimary: cached.lighting.primaryColor)

                if parsedI != nil || parsedLighting != nil {
                    loadedCount += 1
                    let guidEntry = guidList.count >= slotNum ? guidList[slotNum - 1] : nil
                    syncedSlots[slotNum] = HardwareSlotProfile(
                        slot: slotNum,
                        name: (parsedI?.name.isEmpty == false ? parsedI?.name : cached.name),
                        guid: parsedI?.guid ?? guidEntry?.guid ?? cached.guid,
                        hwId: parsedI?.hwId ?? guidEntry?.hwId ?? cached.hwId,
                        lighting: parsedLighting ?? cached.lighting,
                        topButtons: parsedI?.topButtons ?? cached.topButtons,
                        loadedFromKeyboard: true
                    )
                } else if guidList.count >= slotNum {
                    var copy = cached
                    copy.guid = HardwareSlotProfile.normalizedGuid(guidList[slotNum - 1].guid, slot: slotNum)
                    copy.hwId = HardwareSlotProfile.normalizedHwId(guidList[slotNum - 1].hwId, slot: slotNum)
                    syncedSlots[slotNum] = copy
                }

                let prog = 0.25 + Double(slotNum) * 0.23
                Task { @MainActor [weak self] in
                    self?.operationProgress = prog
                    self?.statusMessage = "Read onboard slot \(slotNum) of 3..."
                }
            }

            // Restore selected slot in standalone hardware mode without touching current display
            _ = Self.sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: UInt8(targetActiveSlot - 1)), to: device)
            _ = Self.sendReport(NxpProtocol.operatingModePacket(software: false), to: device)
            _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)

            Task { @MainActor [weak self] in
                guard let self else { return }
                if let parsedInfo {
                    self.deviceInfo = parsedInfo
                    self.pollingRate = parsedInfo.pollingRate
                }
                self.slots = syncedSlots
                self.isBusy = false
                self.operationProgress = 0.0
                self.isStreaming = false
                self.isSoftwareInitialized = false
                self.lastSentPlanar = nil
                if loadedCount > 0 {
                    let fw = parsedInfo.map { "FW \($0.firmwareVersionString) · " } ?? ""
                    self.statusMessage = "\(fw)Synced \(loadedCount)/3 onboard slots"
                } else {
                    self.statusMessage = "Connected: \(self.deviceName) (ready)"
                }
            }
        }
    }

    // MARK: - Live Software Preview (Zero Flash Wear, Dirty-Channel Diffing)

    private func initializeSoftwareModeIfNeeded(device: IOHIDDevice) {
        guard !isSoftwareInitialized else { return }
        isSoftwareInitialized = true
        _ = Self.sendReport(NxpProtocol.operatingModePacket(software: true), to: device)
        _ = Self.sendReport(NxpProtocol.hardwareBrightnessPacket(hardwareBrightness), to: device)
        _ = Self.sendReport(NxpProtocol.setupSoftwareLightingPacket(), to: device)
        _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)
        usleep(12000)
    }

    public func previewCurrentSlotLive() {
        guard let device = connectedDevice, !isBusy else { return }
        let now = Date()
        guard now.timeIntervalSince(lastStreamTime) >= 0.02 else { return }
        lastStreamTime = now

        initializeSoftwareModeIfNeeded(device: device)

        let profile = currentSlotProfile
        let planar = NxpProtocol.buildLivePlanarBuffers(for: profile)
        let packets = NxpProtocol.buildLiveStreamingPackets(
            r: planar.r,
            g: planar.g,
            b: planar.b,
            previous: lastSentPlanar
        )
        guard !packets.isEmpty else { return }

        for pkt in packets {
            Self.sendReport(pkt, to: device)
            usleep(1000) // K70 MK.2 manifest LightingBufferWriteDelay = 1 ms
        }
        lastSentPlanar = planar
        isStreaming = true
        statusMessage = profile.lighting.isPerKeyCustom
            ? "Live Preview: Per-Key Custom"
            : "Live Preview: \(profile.lighting.primaryColor.hexString)"
    }

    public func releaseToHardwareMode() {
        guard let device = connectedDevice else { return }
        lastSentPlanar = nil
        isSoftwareInitialized = false
        isStreaming = false
        let slotIdx = UInt8(max(0, min(2, activeSlot - 1)))
        _ = Self.sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: slotIdx), to: device)
        _ = Self.sendReport(NxpProtocol.operatingModePacket(software: false), to: device)
        _ = Self.sendReport(NxpProtocol.hardwareBrightnessPacket(hardwareBrightness), to: device)
        _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)
        statusMessage = "Keyboard running in standalone hardware mode (Slot \(activeSlot))"
    }

    // MARK: - Single-Slot Switch & Flash Operations

    public func switchToSlot(_ slot: Int) {
        let clamped = max(1, min(3, slot))
        activeSlot = clamped
        lastSentPlanar = nil

        guard let device = connectedDevice, !isBusy else { return }
        let slotIdx = UInt8(clamped - 1)
        let brightnessSnapshot = hardwareBrightness

        hardwareQueue.async { [weak self] in
            _ = Self.sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: slotIdx), to: device)
            _ = Self.sendReport(NxpProtocol.operatingModePacket(software: false), to: device)
            _ = Self.sendReport(NxpProtocol.hardwareBrightnessPacket(brightnessSnapshot), to: device)
            _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isStreaming = false
                self.isSoftwareInitialized = false
                self.statusMessage = "Active Hardware Slot \(clamped): \(self.currentSlotProfile.name)"
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
            }
        }
    }

    /// Writes ONLY the active hardware slot to onboard SPI flash and commits via real status polling.
    public func saveActiveSlotToFlash(thenQuit: Bool = false) {
        guard let device = connectedDevice else {
            statusMessage = "Keyboard not connected"
            return
        }
        guard !isBusy else { return }

        isBusy = true
        operationProgress = 0.05
        let targetSlot = activeSlot
        var profileSnapshot = currentSlotProfile
        profileSnapshot.slot = targetSlot
        let brightnessSnapshot = hardwareBrightness

        statusMessage = "Writing Slot \(targetSlot) (\(profileSnapshot.name))..."

        let onProgress: @Sendable (Double, String) -> Void = { [weak self] prog, msg in
            Task { @MainActor [weak self] in
                self?.operationProgress = prog
                self?.statusMessage = msg
            }
        }

        hardwareQueue.async { [weak self] in
            let success = Self.programSingleSlot(profileSnapshot, brightness: brightnessSnapshot, dev: device, progress: onProgress)

            if success {
                _ = Self.sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: UInt8(targetSlot - 1)), to: device)
                _ = Self.sendReport(NxpProtocol.operatingModePacket(software: false), to: device)
                _ = Self.sendReport(NxpProtocol.hardwareBrightnessPacket(brightnessSnapshot), to: device)
                _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isBusy = false
                self.operationProgress = 0.0
                self.isStreaming = false
                self.isSoftwareInitialized = false
                self.lastSentPlanar = nil

                if success {
                    var updated = profileSnapshot
                    updated.loadedFromKeyboard = true
                    self.slots[targetSlot] = updated
                    self.statusMessage = "✓ Saved Slot \(targetSlot) (\(updated.name)) to flash"
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
                    if thenQuit {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            NSApplication.shared.terminate(nil)
                        }
                    }
                } else {
                    self.statusMessage = "✗ Flash failed on Slot \(targetSlot)"
                }
            }
        }
    }

    /// Maintenance action: cleanly formats and writes all 3 onboard hardware slots sequentially.
    public func rebuildAllThreeSlots() {
        guard let device = connectedDevice, !isBusy else { return }

        isBusy = true
        operationProgress = 0.02
        let snapshot = slots
        let targetSlot = activeSlot
        let brightnessSnapshot = hardwareBrightness

        statusMessage = "Rebuilding all 3 onboard slots..."

        let onProgress: @Sendable (Double, String) -> Void = { [weak self] overall, text in
            Task { @MainActor [weak self] in
                self?.operationProgress = overall
                self?.statusMessage = text
            }
        }

        hardwareQueue.async { [weak self] in
            var allOk = true
            for s in 1...3 {
                var prof = snapshot[s] ?? HardwareSlotProfile.defaultSlot(s, primaryColor: .aperolOrange)
                prof.slot = s
                let ok = Self.programSingleSlot(prof, brightness: brightnessSnapshot, dev: device) { localProg, msg in
                    onProgress((Double(s - 1) + localProg) / 3.0, "Slot \(s)/3 · \(msg)")
                }
                if !ok {
                    allOk = false
                    break
                }
            }

            if allOk {
                _ = Self.sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: UInt8(targetSlot - 1)), to: device)
                _ = Self.sendReport(NxpProtocol.operatingModePacket(software: false), to: device)
                _ = Self.sendReport(NxpProtocol.hardwareBrightnessPacket(brightnessSnapshot), to: device)
                _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isBusy = false
                self.operationProgress = 0.0
                self.isStreaming = false
                self.isSoftwareInitialized = false
                self.lastSentPlanar = nil
                self.statusMessage = allOk
                    ? "✓ Rebuilt all 3 onboard slots successfully"
                    : "✗ Failed while rebuilding slots"
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
            }
        }
    }

    nonisolated private static func programSingleSlot(
        _ profile: HardwareSlotProfile,
        brightness: NxpHardwareBrightness,
        dev: IOHIDDevice,
        progress: @Sendable (Double, String) -> Void
    ) -> Bool {
        let slot0 = UInt8(max(0, min(2, profile.slot - 1)))

        _ = sendReport(NxpProtocol.operatingModePacket(software: true), to: dev)
        _ = sendReport(NxpProtocol.hardwareBrightnessPacket(brightness), to: dev)
        _ = sendReport(NxpProtocol.winLockDisabledPacket(), to: dev)
        usleep(25000)

        let maxBuf = queryMaxBufferSize(dev: dev)
        let guidList = queryProfileGuidList(dev: dev)

        var resolvedProfile = profile
        if guidList.count >= profile.slot {
            let entry = guidList[profile.slot - 1]
            if entry.guid.contains(where: { $0 != 0 }) {
                resolvedProfile.guid = entry.guid
            }
            if entry.hwId.contains(where: { $0 != 0 }) {
                resolvedProfile.hwId = entry.hwId
            }
        }

        progress(0.12, "Registering slot metadata...")
        guard commitProfileInfo(slot0Based: slot0, guid: resolvedProfile.guid, hwId: resolvedProfile.hwId, dev: dev) else {
            return false
        }

        guard sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: slot0), to: dev) else {
            return false
        }
        usleep(60000)

        let files = NxpProtocol.buildProfileFiles(for: resolvedProfile)
        for (idx, file) in files.enumerated() {
            let pct = 0.2 + 0.65 * (Double(idx) / Double(max(1, files.count)))
            progress(pct, "Writing \(file.name)...")
            guard writeFile(name: file.name, data: file.data, maxBufferSize: maxBuf, dev: dev) else {
                return false
            }
        }

        progress(0.9, "Committing to SPI NOR flash...")
        guard commitFlash(dev: dev) else {
            return false
        }
        progress(1.0, "Done")
        return true
    }

    // MARK: - Hardware Controls (Brightness, Polling Rate, Switch Indicator)

    public func applyHardwareBrightness(_ level: NxpHardwareBrightness) {
        hardwareBrightness = level
        guard let device = connectedDevice, !isBusy else { return }
        Self.sendReport(NxpProtocol.hardwareBrightnessPacket(level), to: device)
        statusMessage = "Hardware Brightness: \(level.displayName)"
    }

    public func applyPollingRate(_ rate: NxpPollingRate) {
        pollingRate = rate
        guard let device = connectedDevice, !isBusy else { return }
        hardwareQueue.async { [weak self] in
            let ok = Self.sendReport(NxpProtocol.pollingRatePacket(rate), to: device)
            Task { @MainActor [weak self] in
                self?.statusMessage = ok
                    ? "Polling rate set to \(rate.displayName) (USB may briefly reconnect)"
                    : "Failed to set polling rate"
            }
        }
    }

    public func triggerProfileSwitchIndicator() {
        guard let device = connectedDevice, !isBusy else { return }
        let color = profileSwitchIndicatorColor
        let sec = UInt8(max(1, min(10, profileSwitchIndicatorSeconds)))
        hardwareQueue.async { [weak self] in
            let ok = Self.sendReport(NxpProtocol.profileSwitchIndicationPacket(color: color, durationSeconds: sec), to: device)
            Task { @MainActor [weak self] in
                self?.statusMessage = ok
                    ? "Triggered \(sec)s switch flash (\(color.hexString))"
                    : "Failed to trigger switch indicator"
            }
        }
    }
}
