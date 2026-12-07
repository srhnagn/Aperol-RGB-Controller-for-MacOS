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
        AperolLogger.shared.info("AperolK70Service initialized (activeSlot=\(activeSlot), brightness=\(hardwareBrightness.shortLabel))")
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
            kIOHIDVendorIDKey: Self.corsairVendorID,
            kIOHIDPrimaryUsagePageKey: 0xFFC2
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
                AperolLogger.shared.info("HID Manager opened; scanning \(devices.count) Corsair HID interface(s)")
                for dev in devices {
                    deviceAttached(dev)
                }
            }
        } else {
            AperolLogger.shared.error("IOHIDManagerOpen failed: kr=0x\(String(format: "%08X", UInt32(bitPattern: openStatus)))")
        }
    }

    private func deviceAttached(_ device: IOHIDDevice) {
        guard let productID = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int,
              Self.supportedProductIDs.contains(productID) else {
            return
        }
        guard isOutLightingInterface(device) else { return }
        if connectedDevice == device {
            return
        }

        if let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String {
            deviceName = name
        }

        let usagePage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? 0
        let usage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? Int ?? 0
        AperolLogger.shared.info("Device attached: \(deviceName) (PID=0x\(String(format: "%04X", productID)), usagePage=0x\(String(format: "%04X", usagePage)), usage=0x\(String(format: "%04X", usage)))")

        self.connectedDevice = device
        self.isConnected = true
        self.isSoftwareInitialized = false
        self.lastSentPlanar = nil
        self.statusMessage = "Connected: \(deviceName) — reading onboard profiles..."
        syncFromKeyboard()
    }

    private func deviceDetached(_ device: IOHIDDevice) {
        if connectedDevice == device {
            AperolLogger.shared.info("Device detached: \(deviceName)")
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

    nonisolated private static func isFatalHIDError(_ kr: IOReturn) -> Bool {
        let code = UInt32(bitPattern: kr)
        return code == 0x10000003 // MACH_SEND_INVALID_DEST (detached device)
            || kr == kIOReturnNoDevice
            || kr == kIOReturnNotOpen
            || kr == kIOReturnNotAttached
            || kr == kIOReturnAborted
            || kr == kIOReturnNotResponding
    }

    nonisolated private static func sendReportChecked(_ bytes: [UInt8], to device: IOHIDDevice) -> (ok: Bool, fatal: Bool) {
        let pkt = NxpProtocol.padReport(bytes)
        let kr = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0, pkt, 64)
        if kr == kIOReturnSuccess {
            return (true, false)
        }
        if isFatalHIDError(kr) {
            AperolLogger.shared.error("HID SetReport fatal [\(AperolLogger.hex(bytes, limit: 8))]: feature=0x\(String(format: "%08X", UInt32(bitPattern: kr)))")
            return (false, true)
        }
        let krOut = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, pkt, 64)
        if krOut == kIOReturnSuccess {
            return (true, false)
        }
        let fatal = isFatalHIDError(kr) || isFatalHIDError(krOut)
        AperolLogger.shared.error("HID SetReport failed [\(AperolLogger.hex(bytes, limit: 8))]: feature=0x\(String(format: "%08X", UInt32(bitPattern: kr))), output=0x\(String(format: "%08X", UInt32(bitPattern: krOut)))")
        return (false, fatal)
    }

    @discardableResult
    nonisolated private static func sendReport(_ bytes: [UInt8], to device: IOHIDDevice) -> Bool {
        sendReportChecked(bytes, to: device).ok
    }

    nonisolated private static func matchesResponseHeader(request: [UInt8], resp: [UInt8]) -> Bool {
        guard !request.isEmpty, resp.count >= 4 else { return false }
        if request[0] == 0xFF && request.count >= 2 {
            return (resp[0] == 0x0E && resp[1] == 0xFF && resp[2] == request[1])
                || (resp[0] == 0xFF && resp[1] == request[1])
        }
        if request[0] == 0x0E && request[1] == 0x17 && request.count >= 3 {
            return resp[0] == 0x0E && resp[1] == 0x17 && resp[2] == request[2]
        }
        return resp[0] == request[0] && resp[1] == request[1]
    }

    nonisolated private static func queryReport(
        _ request: [UInt8],
        from device: IOHIDDevice,
        settleUs: useconds_t = 15000,
        maxReadAttempts: Int = 12,
        readIntervalUs: useconds_t = 20000
    ) -> [UInt8]? {
        guard sendReportChecked(request, to: device).ok else { return nil }
        usleep(settleUs)

        var lastStalePrefix: [UInt8]? = nil
        for attempt in 1...maxReadAttempts {
            var resp = [UInt8](repeating: 0, count: 64)
            var len = 64
            let kr = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, &resp, &len)
            guard kr == kIOReturnSuccess else {
                AperolLogger.shared.warn("HID GetReport failed for [\(AperolLogger.hex(request, limit: 6))] attempt \(attempt): kr=0x\(String(format: "%08X", UInt32(bitPattern: kr)))")
                if isFatalHIDError(kr) || kr == kIOReturnTimeout {
                    return nil
                }
                usleep(readIntervalUs)
                continue
            }

            if matchesResponseHeader(request: request, resp: resp) {
                return resp
            }

            let prefix = Array(resp.prefix(8))
            if attempt == 1 || prefix != lastStalePrefix {
                AperolLogger.shared.warn("Stale HID report attempt \(attempt) for req [\(AperolLogger.hex(request, limit: 6))]: got [\(AperolLogger.hex(resp, limit: 8))]")
                lastStalePrefix = prefix
            }
            usleep(readIntervalUs)
        }
        return nil
    }

    nonisolated private static func pollOperationStatus(
        dev: IOHIDDevice,
        initialDelayMs: Int = 35,
        timeoutMs: Int = 10000,
        context: String = ""
    ) -> (st: UInt8, err: UInt8) {
        if initialDelayMs > 0 {
            usleep(useconds_t(initialDelayMs * 1000))
        }
        let start = Date()
        let statusReq = NxpProtocol.operationStatusRequestPacket()
        var lastSt: UInt8 = 0xFE
        var lastErr: UInt8 = 0xFE
        var sendFailures = 0
        var loggedSyncInProgress = false
        var loggedWaitingForResponse = false

        while true {
            let elapsedMs = Date().timeIntervalSince(start) * 1000.0
            if elapsedMs >= Double(timeoutMs) { break }

            let sendRes = sendReportChecked(statusReq, to: dev)
            if sendRes.fatal {
                AperolLogger.shared.error("opStatus(\(context)) aborted: HID device detached/unreachable")
                return (0xFE, 0xFE)
            }
            if !sendRes.ok {
                sendFailures += 1
                if sendFailures >= 2 {
                    return (0xFE, 0xFE)
                }
                usleep(100000)
                continue
            }
            sendFailures = 0
            usleep(15000)

            let readWindowStart = Date()
            let remainingWindowMs = max(50.0, Double(timeoutMs) - Date().timeIntervalSince(start) * 1000.0)
            let readLimitMs = min(2500.0, remainingWindowMs)

            while Date().timeIntervalSince(readWindowStart) * 1000.0 < readLimitMs {
                var resp = [UInt8](repeating: 0, count: 64)
                var len = 64
                let kr = IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, 0, &resp, &len)
                guard kr == kIOReturnSuccess else {
                    AperolLogger.shared.warn("opStatus(\(context)) GetReport failed: kr=0x\(String(format: "%08X", UInt32(bitPattern: kr)))")
                    if isFatalHIDError(kr) || kr == kIOReturnTimeout {
                        return (0xFE, 0xFE)
                    }
                    break
                }

                if resp[0] == 0x0E && resp[1] == 0x17 && resp[2] == 0x0D {
                    let st = resp[4]
                    let err = resp[5]
                    lastSt = st
                    lastErr = err
                    if st == 0x0C || st == 0x0D {
                        if st == 0x0C && !loggedSyncInProgress {
                            AperolLogger.shared.info("opStatus(\(context)) -> SyncInProgress (0x0C), waiting...")
                            loggedSyncInProgress = true
                        }
                        usleep(150000)
                        break
                    }
                    if st != 0x00 && st != 0x04 {
                        AperolLogger.shared.warn("opStatus(\(context)) -> \(NxpProtocol.statusDescription(st)) (st=0x\(String(format: "%02X", st)), err=0x\(String(format: "%02X", err)))")
                    }
                    return (st, err)
                } else {
                    if !loggedWaitingForResponse {
                        AperolLogger.shared.debug("opStatus(\(context)) waiting for MCU reply (got [\(AperolLogger.hex(resp, limit: 6))])")
                        loggedWaitingForResponse = true
                    }
                    usleep(40000)
                }
            }
        }
        AperolLogger.shared.error("opStatus(\(context)) timed out after \(timeoutMs)ms (last st=0x\(String(format: "%02X", lastSt)), err=0x\(String(format: "%02X", lastErr)))")
        return (lastSt, lastErr)
    }

    nonisolated private static func queryMaxBufferSize(dev: IOHIDDevice) -> Int {
        guard let resp = queryReport(NxpProtocol.maxBufferSizeRequestPacket(), from: dev) else {
            AperolLogger.shared.warn("queryMaxBufferSize failed; falling back to 300B")
            return 300
        }
        let parsed = NxpProtocol.parseMaxBufferSize(resp)
        AperolLogger.shared.info("MCU maxBufferSize = \(parsed)B (raw [\(AperolLogger.hex(resp, limit: 16))])")
        return parsed
    }

    nonisolated private static func queryProfileGuidList(dev: IOHIDDevice) -> [(guid: [UInt8], hwId: [UInt8])] {
        guard let resp = queryReport(NxpProtocol.profileGuidListRequestPacket(), from: dev) else {
            AperolLogger.shared.warn("queryProfileGuidList failed")
            return []
        }
        return NxpProtocol.parseProfileGuidList(resp)
    }

    nonisolated private static func closeFile(dev: IOHIDDevice) {
        _ = sendReport(NxpProtocol.closeFilePacket(), to: dev)
        _ = pollOperationStatus(dev: dev, timeoutMs: 4000, context: "closeFile")
    }

    @discardableResult
    nonisolated private static func commitFlash(
        dev: IOHIDDevice,
        settleMs: Int = 3000,
        timeoutMs: Int = 20000,
        context: String = "commitFlash"
    ) -> (ok: Bool, status: UInt8) {
        AperolLogger.shared.info("commitFlash(\(context)) -> 0x07 0x17 0x0E (settle \(settleMs)ms)...")
        let sendRes = sendReportChecked(NxpProtocol.commitFlashPacket(), to: dev)
        guard sendRes.ok else {
            return (false, 0xFE)
        }
        usleep(useconds_t(settleMs * 1000))

        // FIFO Fence: force MCU to overwrite Feature buffer with [0E 17 01 ...] so no stale [0E 17 0D 00 00] survives
        if let fence = queryReport(
            NxpProtocol.maxBufferSizeRequestPacket(),
            from: dev,
            settleUs: 25000,
            maxReadAttempts: 25,
            readIntervalUs: 60000
        ) {
            let bufSz = NxpProtocol.parseMaxBufferSize(fence)
            AperolLogger.shared.debug("commitFlash(\(context)) FIFO fence confirmed MCU ready (maxBuf=\(bufSz)B)")
        } else {
            AperolLogger.shared.warn("commitFlash(\(context)) FIFO fence timed out; polling status anyway")
        }

        let res = pollOperationStatus(dev: dev, initialDelayMs: 50, timeoutMs: timeoutMs, context: context)
        let ok = (res.st == 0x00 || res.st == 0x04)
        if !ok {
            AperolLogger.shared.error("commitFlash(\(context)) failed: \(NxpProtocol.statusDescription(res.st))")
        } else {
            AperolLogger.shared.info("commitFlash(\(context)) completed cleanly (st=0x\(String(format: "%02X", res.st)))")
        }
        return (ok, res.st)
    }

    nonisolated private static func clearProfile(
        slot0Based: UInt8,
        dev: IOHIDDevice
    ) -> (ok: Bool, detail: String) {
        let pkt = NxpProtocol.clearProfileInfoPacket(slot0Based: slot0Based)
        AperolLogger.shared.info("clearProfile(slot=\(slot0Based + 1)) -> 0x07 0x15 null GUID")

        for attempt in 1...5 {
            let sendRes = sendReportChecked(pkt, to: dev)
            guard sendRes.ok else {
                return (false, "clearProfile HID write failed (attempt \(attempt))")
            }
            let res = pollOperationStatus(dev: dev, initialDelayMs: 300, timeoutMs: 15000, context: "clearProfile[\(slot0Based + 1)].\(attempt)")
            if res.st == 0x00 || res.st == 0x04 {
                let commitRes = commitFlash(dev: dev, settleMs: 2500, timeoutMs: 20000, context: "clearProfile[\(slot0Based + 1)]")
                if commitRes.ok {
                    AperolLogger.shared.info("clearProfile(slot=\(slot0Based + 1)) committed cleanly")
                    return (true, "OK")
                }
                return (false, "clearProfile commit failed: \(NxpProtocol.statusDescription(commitRes.status))")
            }
            if res.st == 0xFE {
                return (false, "clearProfile failed: HIDReadFailed")
            }
            if res.st == 0x0C {
                AperolLogger.shared.info("clearProfile got 0x0C SyncInProgress; committing flash and retrying")
                let syncRes = commitFlash(dev: dev, settleMs: 2500, timeoutMs: 20000, context: "clearProfile[\(slot0Based + 1)].sync")
                if !syncRes.ok && syncRes.status == 0xFE {
                    return (false, "clearProfile failed: HIDReadFailed")
                }
            } else {
                usleep(200000)
            }
        }
        return (false, "clearProfile exhausted 5 attempts")
    }

    nonisolated private static func commitProfileInfo(
        slot0Based: UInt8,
        guid: [UInt8],
        hwId: [UInt8],
        dev: IOHIDDevice
    ) -> (ok: Bool, detail: String) {
        let pkt = NxpProtocol.commitProfileInfoPacket(slot0Based: slot0Based, guid: guid, hwId: hwId)
        AperolLogger.shared.info("commitProfileInfo(slot=\(slot0Based + 1), guid=\(AperolLogger.hex(guid, limit: 16)), hwId=\(AperolLogger.hex(hwId, limit: 3)))")

        for attempt in 1...3 {
            let sendRes = sendReportChecked(pkt, to: dev)
            guard sendRes.ok else {
                return (false, "commitProfileInfo HID write failed (attempt \(attempt))")
            }
            let res = pollOperationStatus(dev: dev, initialDelayMs: 150, timeoutMs: 15000, context: "commitProfileInfo[\(slot0Based + 1)].\(attempt)")
            if res.st == 0x00 || res.st == 0x04 {
                return (true, "OK")
            }
            if res.st == 0xFE {
                return (false, "commitProfileInfo failed: HIDReadFailed")
            }
            if res.st == 0x0C {
                AperolLogger.shared.info("commitProfileInfo got 0x0C SyncInProgress; committing flash and retrying")
                let syncRes = commitFlash(dev: dev, settleMs: 2500, timeoutMs: 20000, context: "commitProfileInfo.sync")
                if !syncRes.ok && syncRes.status == 0xFE {
                    return (false, "commitProfileInfo failed: HIDReadFailed")
                }
            } else {
                usleep(200000)
            }
        }
        return (false, "commitProfileInfo failed after 3 attempts")
    }

    nonisolated private static func openFileForWrite(
        name: String,
        dev: IOHIDDevice,
        timeoutMs: Int = 10000
    ) -> (ok: Bool, detail: String) {
        let openPkt = NxpProtocol.openWritePacket(filename: name)
        let start = Date()
        var lastStatus: UInt8 = 0xFE

        while Date().timeIntervalSince(start) * 1000.0 < Double(timeoutMs) {
            let sendRes = sendReportChecked(openPkt, to: dev)
            if sendRes.fatal {
                return (false, "openWrite(\(name)) failed: HID disconnected")
            }
            if !sendRes.ok {
                usleep(150000)
                continue
            }
            let res = pollOperationStatus(dev: dev, initialDelayMs: 45, timeoutMs: 4000, context: "openWrite \(name)")
            lastStatus = res.st
            if res.st == 0x00 || res.st == 0x04 {
                return (true, "OK")
            }
            if res.st == 0xFE {
                return (false, "openWrite(\(name)) failed: HIDReadFailed")
            }
            if res.st == 0x03 {
                closeFile(dev: dev)
            } else if res.st == 0x0C {
                let syncRes = commitFlash(dev: dev, settleMs: 2500, timeoutMs: 20000, context: "openWrite.sync")
                if !syncRes.ok && syncRes.status == 0xFE {
                    return (false, "openWrite(\(name)) failed: HIDReadFailed")
                }
            } else {
                usleep(200000)
            }
        }
        return (false, "openWrite(\(name)) failed: \(NxpProtocol.statusDescription(lastStatus))")
    }

    nonisolated private static func writeFile(
        name: String,
        data: [UInt8],
        maxBufferSize: Int,
        dev: IOHIDDevice
    ) -> (ok: Bool, detail: String) {
        AperolLogger.shared.info("writeFile(\(name), \(data.count)B)")
        let openRes = openFileForWrite(name: name, dev: dev)
        guard openRes.ok else {
            return openRes
        }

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
                    return (false, "writeFile(\(name)) data packet \(p) HID write failed")
                }
                usleep(12000) // Safe USB HID FIFO pacing matching iCUE/v1
            }

            // Send 0x09 flush ONCE per chunk, then poll status cleanly (matching iCUE 0xa5a10)
            guard sendReport(NxpProtocol.flushWriteChunkPacket(), to: dev) else {
                closeFile(dev: dev)
                return (false, "writeFile(\(name)) flush 0x09 HID write failed")
            }
            let flushRes = pollOperationStatus(dev: dev, initialDelayMs: 45, timeoutMs: 8000, context: "flush \(name) @\(offset)")
            guard flushRes.st == 0x00 || flushRes.st == 0x04 else {
                closeFile(dev: dev)
                return (false, "writeFile(\(name)) flush failed: \(NxpProtocol.statusDescription(flushRes.st))")
            }
            offset += batchLen
        }
        closeFile(dev: dev)
        usleep(data.count >= 500 ? 250000 : 40000)
        return (true, "OK")
    }

    nonisolated private static func readFile(
        name: String,
        maxBufferSize: Int,
        dev: IOHIDDevice
    ) -> [UInt8]? {
        guard sendReport(NxpProtocol.openReadPacket(filename: name), to: dev) else { return nil }
        let openRes = pollOperationStatus(dev: dev, initialDelayMs: 35, timeoutMs: 2500, context: "openRead \(name)")
        if openRes.st == 0x03 {
            closeFile(dev: dev)
            return nil
        }
        guard openRes.st == 0x00 else {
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
            let loadRes = pollOperationStatus(dev: dev, timeoutMs: 3000, context: "loadRead \(name)")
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
                    settleUs: 6000,
                    maxReadAttempts: 12,
                    readIntervalUs: 10000
                ) else {
                    closeFile(dev: dev)
                    return nil
                }
                output.append(contentsOf: bufResp[4..<(4 + pktLen)])
                batchRead += pktLen
            }
        }

        closeFile(dev: dev)
        AperolLogger.shared.debug("readFile(\(name)) -> \(output.count)B")
        return output
    }

    // MARK: - Flash Readback (On Connect / Sync)

    public func syncFromKeyboard() {
        guard let device = connectedDevice, !isBusy else { return }
        isBusy = true
        operationProgress = 0.05
        statusMessage = "Reading device info & onboard slots..."
        AperolLogger.shared.info("Starting syncFromKeyboard()")

        let currentCache = self.slots
        let targetActiveSlot = self.activeSlot

        hardwareQueue.async { [weak self] in
            // Always keep WinLock disabled on macOS
            _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)
            usleep(50000)

            let infoResp = Self.queryReport(NxpProtocol.deviceInfoRequestPacket(), from: device)
            let parsedInfo = infoResp.flatMap { NxpProtocol.parseDeviceInfo($0) }
            if let parsedInfo {
                AperolLogger.shared.info("DeviceInfo: FW=\(parsedInfo.firmwareVersionString), BL=\(parsedInfo.bootloaderVersionString), poll=\(parsedInfo.pollingRate.displayName), layout=\(parsedInfo.layout.displayName)")
            } else {
                AperolLogger.shared.warn("DeviceInfo parse failed; raw=[\(infoResp.map { AperolLogger.hex($0, limit: 24) } ?? "nil")]")
            }

            let maxBuf = Self.queryMaxBufferSize(dev: device)
            let guidList = Self.queryProfileGuidList(dev: device)
            AperolLogger.shared.info("GUID list returned \(guidList.count) slot metadata entry(ies)")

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

                AperolLogger.shared.info("Slot \(slotNum) readback: files=\(Array(slotFiles.keys).sorted().joined(separator: ",")), name='\(parsedI?.name ?? "<none>")', mode=\(parsedLighting?.mode.rawValue ?? "<none>")")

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
                AperolLogger.shared.info("syncFromKeyboard complete: loaded \(loadedCount)/3 slots")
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
        AperolLogger.shared.info("Releasing to standalone hardware mode (slot \(activeSlot))")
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
        AperolLogger.shared.info("switchToSlot(\(clamped))")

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

    /// Writes ONLY the active hardware slot to onboard SPI flash using iCUE's exact clear -> write -> commit flow.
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

        AperolLogger.shared.info("saveActiveSlotToFlash started: slot=\(targetSlot), name='\(profileSnapshot.name)', mode=\(profileSnapshot.lighting.mode.rawValue), thenQuit=\(thenQuit)")
        statusMessage = "Writing Slot \(targetSlot) (\(profileSnapshot.name))..."

        let onProgress: @Sendable (Double, String) -> Void = { [weak self] prog, msg in
            Task { @MainActor [weak self] in
                self?.operationProgress = prog
                self?.statusMessage = msg
            }
        }

        hardwareQueue.async { [weak self] in
            let result = Self.programSingleSlot(profileSnapshot, brightness: brightnessSnapshot, dev: device, progress: onProgress)

            if result.ok {
                usleep(100000)
                _ = Self.sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: UInt8(targetSlot - 1)), to: device)
                usleep(80000)
                _ = Self.sendReport(NxpProtocol.operatingModePacket(software: false), to: device)
                usleep(40000)
                _ = Self.sendReport(NxpProtocol.hardwareBrightnessPacket(brightnessSnapshot), to: device)
                _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)
            } else {
                _ = Self.sendReport(NxpProtocol.operatingModePacket(software: false), to: device)
                _ = Self.sendReport(NxpProtocol.winLockDisabledPacket(), to: device)
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isBusy = false
                self.operationProgress = 0.0
                self.isStreaming = false
                self.isSoftwareInitialized = false
                self.lastSentPlanar = nil

                if result.ok {
                    var updated = profileSnapshot
                    updated.loadedFromKeyboard = true
                    self.slots[targetSlot] = updated
                    self.statusMessage = "✓ Saved Slot \(targetSlot) (\(updated.name)) to flash"
                    AperolLogger.shared.info("saveActiveSlotToFlash SUCCEEDED on slot \(targetSlot)")
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
                    if thenQuit {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            NSApplication.shared.terminate(nil)
                        }
                    }
                } else {
                    let detail = result.errorDetail ?? "Unknown error"
                    self.statusMessage = "✗ Slot \(targetSlot): \(detail)"
                    AperolLogger.shared.error("saveActiveSlotToFlash FAILED on slot \(targetSlot): \(detail)")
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

        AperolLogger.shared.info("rebuildAllThreeSlots started")
        statusMessage = "Rebuilding all 3 onboard slots..."

        let onProgress: @Sendable (Double, String) -> Void = { [weak self] overall, text in
            Task { @MainActor [weak self] in
                self?.operationProgress = overall
                self?.statusMessage = text
            }
        }

        hardwareQueue.async { [weak self] in
            var failureDetail: String? = nil
            for s in 1...3 {
                var prof = snapshot[s] ?? HardwareSlotProfile.defaultSlot(s, primaryColor: .aperolOrange)
                prof.slot = s
                let res = Self.programSingleSlot(prof, brightness: brightnessSnapshot, dev: device) { localProg, msg in
                    onProgress((Double(s - 1) + localProg) / 3.0, "Slot \(s)/3 · \(msg)")
                }
                if !res.ok {
                    failureDetail = "Slot \(s): \(res.errorDetail ?? "Failed")"
                    break
                }
            }

            if failureDetail == nil {
                usleep(100000)
                _ = Self.sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: UInt8(targetSlot - 1)), to: device)
                usleep(80000)
                _ = Self.sendReport(NxpProtocol.operatingModePacket(software: false), to: device)
                usleep(40000)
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
                if let failureDetail {
                    self.statusMessage = "✗ Rebuild failed (\(failureDetail))"
                    AperolLogger.shared.error("rebuildAllThreeSlots FAILED: \(failureDetail)")
                } else {
                    self.statusMessage = "✓ Rebuilt all 3 onboard slots successfully"
                    AperolLogger.shared.info("rebuildAllThreeSlots SUCCEEDED")
                }
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
            }
        }
    }

    nonisolated private static func programSingleSlot(
        _ profile: HardwareSlotProfile,
        brightness: NxpHardwareBrightness,
        dev: IOHIDDevice,
        progress: @Sendable (Double, String) -> Void
    ) -> (ok: Bool, errorDetail: String?) {
        let slot0 = UInt8(max(0, min(2, profile.slot - 1)))

        _ = sendReport(NxpProtocol.operatingModePacket(software: true), to: dev)
        _ = sendReport(NxpProtocol.hardwareBrightnessPacket(brightness), to: dev)
        _ = sendReport(NxpProtocol.winLockDisabledPacket(), to: dev)
        usleep(40000)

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

        AperolLogger.shared.info("programSingleSlot(slot=\(profile.slot), mode=\(resolvedProfile.lighting.mode.displayName), maxBuf=\(maxBuf)B)")

        // Step 1: Clear existing slot directory & old files (matches iCUE writeProfilePackage -> clearProfile)
        progress(0.08, "Clearing old slot data...")
        let clearRes = clearProfile(slot0Based: slot0, dev: dev)
        guard clearRes.ok else {
            return (false, clearRes.detail)
        }

        // Step 2: Register new GUID / hwId metadata
        progress(0.22, "Registering slot metadata...")
        let infoRes = commitProfileInfo(slot0Based: slot0, guid: resolvedProfile.guid, hwId: resolvedProfile.hwId, dev: dev)
        guard infoRes.ok else {
            return (false, infoRes.detail)
        }

        // Step 3: Select active slot directory
        progress(0.30, "Selecting slot \(profile.slot)...")
        guard sendReport(NxpProtocol.setCurrentProfilePacket(slot0Based: slot0), to: dev) else {
            return (false, "setCurrentProfile HID write failed")
        }
        usleep(100000)

        // Step 4: Write all profile & lighting files
        let files = NxpProtocol.buildProfileFiles(for: resolvedProfile)
        AperolLogger.shared.info("programSingleSlot(slot=\(profile.slot)) writing \(files.count) files: \(files.map { "\($0.name)(\($0.data.count)B)" }.joined(separator: ", "))")

        for (idx, file) in files.enumerated() {
            let pct = 0.35 + 0.50 * (Double(idx) / Double(max(1, files.count)))
            progress(pct, "Writing \(file.name)...")
            let wr = writeFile(name: file.name, data: file.data, maxBufferSize: maxBuf, dev: dev)
            guard wr.ok else {
                return (false, wr.detail)
            }
        }

        // Step 5: Final SPI NOR flash commit (0x0E)
        progress(0.90, "Committing to SPI NOR flash...")
        let commitRes = commitFlash(dev: dev, settleMs: 3500, timeoutMs: 20000, context: "finalCommit[\(profile.slot)]")
        guard commitRes.ok else {
            return (false, "Final commit failed: \(NxpProtocol.statusDescription(commitRes.status))")
        }
        progress(1.0, "Done")
        return (true, nil)
    }

    // MARK: - Hardware Controls (Brightness, Polling Rate, Switch Indicator)

    public func applyHardwareBrightness(_ level: NxpHardwareBrightness) {
        hardwareBrightness = level
        AperolLogger.shared.info("applyHardwareBrightness(\(level.shortLabel))")
        guard let device = connectedDevice, !isBusy else { return }
        Self.sendReport(NxpProtocol.hardwareBrightnessPacket(level), to: device)
        statusMessage = "Hardware Brightness: \(level.displayName)"
    }

    public func applyPollingRate(_ rate: NxpPollingRate) {
        pollingRate = rate
        AperolLogger.shared.info("applyPollingRate(\(rate.displayName))")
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
        AperolLogger.shared.info("triggerProfileSwitchIndicator(color=\(color.hexString), sec=\(sec))")
        hardwareQueue.async { [weak self] in
            let ok = Self.sendReport(NxpProtocol.profileSwitchIndicationPacket(color: color, durationSeconds: sec), to: device)
            Task { @MainActor [weak self] in
                self?.statusMessage = ok
                    ? "Triggered \(sec)s switch flash (\(color.hexString))"
                    : "Failed to trigger switch indicator"
            }
        }
    }

    // MARK: - Diagnostic Logs

    public var logFilePath: String {
        AperolLogger.shared.logFileURL.path
    }

    public func openLogFile() {
        NSWorkspace.shared.open(AperolLogger.shared.logFileURL)
    }

    public func copyRecentLogsToClipboard() {
        let text = AperolLogger.shared.readRecentLines(200)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        statusMessage = "Copied diagnostic logs to clipboard"
    }

    public func clearLogFile() {
        AperolLogger.shared.clearLog()
        statusMessage = "Diagnostic log cleared"
    }
}
