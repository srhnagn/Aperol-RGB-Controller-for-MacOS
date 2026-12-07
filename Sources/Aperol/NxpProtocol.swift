// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Aperol

import AppKit
import Foundation
import SwiftUI

// MARK: - Color & Top Button Models

/// Discrete 8-bit RGB color used across Corsair NXP HID reports and flash profile files.
public struct RGBColor: Codable, Equatable, Hashable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    public init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else { return nil }
        self.r = UInt8((val >> 16) & 0xFF)
        self.g = UInt8((val >> 8) & 0xFF)
        self.b = UInt8(val & 0xFF)
    }

    public init(swiftUIColor: Color) {
        let ns = NSColor(swiftUIColor).usingColorSpace(.sRGB) ?? NSColor(swiftUIColor)
        self.r = UInt8(clamping: Int((ns.redComponent * 255.0).rounded()))
        self.g = UInt8(clamping: Int((ns.greenComponent * 255.0).rounded()))
        self.b = UInt8(clamping: Int((ns.blueComponent * 255.0).rounded()))
    }

    public var swiftUIColor: Color {
        Color(red: Double(r) / 255.0, green: Double(g) / 255.0, blue: Double(b) / 255.0)
    }

    public var hexString: String {
        String(format: "#%02X%02X%02X", r, g, b)
    }

    public func scaled(by factor: Double) -> RGBColor {
        let clamped = max(0.0, min(1.0, factor))
        return RGBColor(
            r: UInt8(clamping: Int((Double(r) * clamped).rounded())),
            g: UInt8(clamping: Int((Double(g) * clamped).rounded())),
            b: UInt8(clamping: Int((Double(b) * clamped).rounded()))
        )
    }

    public static let aperolOrange = RGBColor(r: 242, g: 101, b: 34)
    public static let pureRed = RGBColor(r: 255, g: 0, b: 0)
    public static let deepCyan = RGBColor(r: 0, g: 200, b: 255)
    public static let white = RGBColor(r: 255, g: 255, b: 255)
    public static let black = RGBColor(r: 0, g: 0, b: 0)
}

/// Customizable color preset stored in UserDefaults.
public struct ColorPreset: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(id: UUID = UUID(), name: String, red: Double, green: Double, blue: Double) {
        self.id = id
        self.name = name
        self.red = red
        self.green = green
        self.blue = blue
    }

    public var rgb: RGBColor {
        RGBColor(
            r: UInt8(clamping: Int((red * 255.0).rounded())),
            g: UInt8(clamping: Int((green * 255.0).rounded())),
            b: UInt8(clamping: Int((blue * 255.0).rounded()))
        )
    }

    public var color: Color {
        Color(red: red, green: green, blue: blue)
    }

    public var hexString: String {
        rgb.hexString
    }
}

/// Top 3 protected button colors stored in `PROFILE.I[253...264]`.
public struct TopButtonColors: Codable, Equatable, Sendable {
    public var autoSync: Bool
    public var profile: RGBColor
    public var brightness: RGBColor
    public var winLockLocked: RGBColor
    public var winLockUnlocked: RGBColor

    public init(
        autoSync: Bool = true,
        profile: RGBColor = .aperolOrange,
        brightness: RGBColor = .aperolOrange,
        winLockLocked: RGBColor = .aperolOrange,
        winLockUnlocked: RGBColor = .aperolOrange
    ) {
        self.autoSync = autoSync
        self.profile = profile
        self.brightness = brightness
        self.winLockLocked = winLockLocked
        self.winLockUnlocked = winLockUnlocked
    }

    /// Resolves to uniform `primary` when `autoSync` is enabled, otherwise returns individual colors.
    public func resolved(primary: RGBColor) -> TopButtonColors {
        if autoSync {
            return TopButtonColors(
                autoSync: true,
                profile: primary,
                brightness: primary,
                winLockLocked: primary,
                winLockUnlocked: primary
            )
        }
        return self
    }
}

// MARK: - NXP Hardware Enums

public enum NxpEffectSpeed: UInt8, CaseIterable, Codable, Sendable {
    case slow = 1
    case medium = 2
    case fast = 3

    public var displayName: String {
        switch self {
        case .slow: return "Slow"
        case .medium: return "Medium"
        case .fast: return "Fast"
        }
    }
}

public enum NxpEffectDuration: UInt8, CaseIterable, Codable, Sendable {
    case short = 1
    case medium = 2
    case long = 3

    public var displayName: String {
        switch self {
        case .short: return "Short"
        case .medium: return "Medium"
        case .long: return "Long"
        }
    }
}

public enum NxpEffectDirection: UInt8, CaseIterable, Codable, Sendable {
    case left = 1
    case right = 2
    case up = 3
    case down = 4
    case clockwise = 5
    case counterClockwise = 6

    public var displayName: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .up: return "Up"
        case .down: return "Down"
        case .clockwise: return "Clockwise"
        case .counterClockwise: return "Counter-CW"
        }
    }

    public static var waveDirections: [NxpEffectDirection] { [.left, .right, .up, .down] }
    public static var spiralDirections: [NxpEffectDirection] { [.clockwise, .counterClockwise] }
}

public enum NxpPollingRate: UInt8, CaseIterable, Codable, Sendable {
    case hz1000 = 1
    case hz500 = 2
    case hz250 = 4
    case hz125 = 8

    public var displayName: String {
        switch self {
        case .hz1000: return "1000 Hz"
        case .hz500: return "500 Hz"
        case .hz250: return "250 Hz"
        case .hz125: return "125 Hz"
        }
    }
}

public enum NxpHardwareBrightness: UInt8, CaseIterable, Codable, Sendable {
    case off = 0
    case low = 1
    case medium = 2
    case high = 3

    public var displayName: String {
        switch self {
        case .off: return "Off (0%)"
        case .low: return "Low (33%)"
        case .medium: return "Med (66%)"
        case .high: return "Max (100%)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .off: return "0%"
        case .low: return "33%"
        case .medium: return "66%"
        case .high: return "100%"
        }
    }

    public var scalar: Double {
        switch self {
        case .off: return 0.0
        case .low: return 0.33
        case .medium: return 0.66
        case .high: return 1.0
        }
    }
}

public enum NxpHardwareLayout: UInt8, CaseIterable, Codable, Sendable {
    case us = 0
    case ukIso = 1
    case br = 2
    case jp = 3
    case kr = 4

    public var displayName: String {
        switch self {
        case .us: return "ANSI (US)"
        case .ukIso: return "ISO (UK / TR / EU)"
        case .br: return "ABNT2 (BR)"
        case .jp: return "JIS (JP)"
        case .kr: return "KR"
        }
    }

    public var isISO: Bool {
        self == .ukIso || self == .br
    }
}

public struct NxpDeviceInfo: Equatable, Sendable {
    public let firmwareMajor: Int
    public let firmwareMinor: Int
    public let bootloaderMajor: Int
    public let bootloaderMinor: Int
    public let pollingRate: NxpPollingRate
    public let layout: NxpHardwareLayout

    public var firmwareVersionString: String {
        String(format: "%d.%02d", firmwareMajor, firmwareMinor)
    }

    public var bootloaderVersionString: String {
        String(format: "%d.%02d", bootloaderMajor, bootloaderMinor)
    }
}

// MARK: - Lighting & Profile Models

/// All onboard hardware lighting effects supported by K70 RGB MK.2 SPI flash.
public enum HardwareLightingMode: String, CaseIterable, Codable, Sendable {
    case staticLighting
    case rainbowWave
    case spiralRainbow
    case colorShift
    case colorPulse
    case colorWave
    case visor
    case rain
    case typeLightingKey
    case typeLightingRipple
    case gradient

    public var effectByte: UInt8 {
        switch self {
        case .colorShift: return 0x00
        case .colorPulse: return 0x01
        case .spiralRainbow: return 0x02
        case .rainbowWave: return 0x03
        case .colorWave: return 0x04
        case .visor: return 0x05
        case .rain: return 0x06
        case .staticLighting: return 0x07
        case .typeLightingKey: return 0x08
        case .typeLightingRipple: return 0x09
        case .gradient: return 0x0B
        }
    }

    public var displayName: String {
        switch self {
        case .staticLighting: return "Static Color"
        case .rainbowWave: return "Rainbow Wave"
        case .spiralRainbow: return "Spiral Rainbow"
        case .colorShift: return "Color Shift"
        case .colorPulse: return "Color Pulse"
        case .colorWave: return "Color Wave"
        case .visor: return "Visor"
        case .rain: return "Rain"
        case .typeLightingKey: return "Type Lighting (Key)"
        case .typeLightingRipple: return "Type Lighting (Ripple)"
        case .gradient: return "Smooth Gradient"
        }
    }

    public var supportsSpeed: Bool {
        switch self {
        case .rainbowWave, .spiralRainbow, .colorShift, .colorPulse,
             .colorWave, .visor, .rain, .typeLightingRipple:
            return true
        case .staticLighting, .typeLightingKey, .gradient:
            return false
        }
    }

    public var supportsDurationStep: Bool {
        self == .typeLightingKey
    }

    public var supportsWaveDirection: Bool {
        self == .rainbowWave || self == .colorWave
    }

    public var supportsSpiralDirection: Bool {
        self == .spiralRainbow
    }

    public var supportsTwoColorOrRandom: Bool {
        switch self {
        case .colorShift, .colorPulse, .colorWave, .visor, .rain,
             .typeLightingKey, .typeLightingRipple:
            return true
        case .staticLighting, .rainbowWave, .spiralRainbow, .gradient:
            return false
        }
    }

    public static func fromBasicEffectByte(_ byte: UInt8) -> HardwareLightingMode? {
        switch byte {
        case 0x00: return .colorShift
        case 0x01: return .colorPulse
        case 0x02: return .spiralRainbow
        case 0x03: return .rainbowWave
        case 0x04: return .colorWave
        case 0x05: return .visor
        case 0x06: return .rain
        case 0x07: return .staticLighting
        case 0x08: return .typeLightingKey
        case 0x09: return .typeLightingRipple
        case 0x0B: return .gradient
        default: return nil
        }
    }
}

public struct HardwareLightingConfig: Codable, Equatable, Sendable {
    public var mode: HardwareLightingMode
    public var primaryColor: RGBColor
    public var secondaryColor: RGBColor
    public var tertiaryColor: RGBColor?
    public var useRandomColors: Bool
    public var speed: NxpEffectSpeed
    public var duration: NxpEffectDuration
    public var gradientDurationSeconds: Double
    public var direction: NxpEffectDirection
    public var isPerKeyCustom: Bool
    public var perKeyColors: [String: RGBColor]

    public init(
        mode: HardwareLightingMode = .staticLighting,
        primaryColor: RGBColor = .aperolOrange,
        secondaryColor: RGBColor = .deepCyan,
        tertiaryColor: RGBColor? = nil,
        useRandomColors: Bool = false,
        speed: NxpEffectSpeed = .medium,
        duration: NxpEffectDuration = .medium,
        gradientDurationSeconds: Double = 5.0,
        direction: NxpEffectDirection = .right,
        isPerKeyCustom: Bool = false,
        perKeyColors: [String: RGBColor] = [:]
    ) {
        self.mode = mode
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.tertiaryColor = tertiaryColor
        self.useRandomColors = useRandomColors
        self.speed = speed
        self.duration = duration
        self.gradientDurationSeconds = gradientDurationSeconds
        self.direction = direction
        self.isPerKeyCustom = isPerKeyCustom
        self.perKeyColors = perKeyColors
    }

    /// Returns the resolved color for a flashable LED ID.
    public func color(forLedId id: String) -> RGBColor {
        if isPerKeyCustom, let custom = perKeyColors[id] {
            return custom
        }
        return primaryColor
    }
}

public struct HardwareSlotProfile: Codable, Equatable, Sendable {
    public var slot: Int
    public var name: String
    public var guid: [UInt8]
    public var hwId: [UInt8]
    public var lighting: HardwareLightingConfig
    public var topButtons: TopButtonColors
    public var loadedFromKeyboard: Bool

    public init(
        slot: Int,
        name: String? = nil,
        guid: [UInt8]? = nil,
        hwId: [UInt8]? = nil,
        lighting: HardwareLightingConfig = HardwareLightingConfig(),
        topButtons: TopButtonColors = TopButtonColors(),
        loadedFromKeyboard: Bool = false
    ) {
        let clampedSlot = max(1, min(3, slot))
        self.slot = clampedSlot
        self.name = name ?? "Slot \(clampedSlot)"
        self.guid = Self.normalizedGuid(guid, slot: clampedSlot)
        self.hwId = Self.normalizedHwId(hwId, slot: clampedSlot)
        self.lighting = lighting
        self.topButtons = topButtons
        self.loadedFromKeyboard = loadedFromKeyboard
    }

    public static func defaultSlot(_ slot: Int, primaryColor: RGBColor) -> HardwareSlotProfile {
        HardwareSlotProfile(
            slot: slot,
            name: "Slot \(slot)",
            lighting: HardwareLightingConfig(primaryColor: primaryColor),
            topButtons: TopButtonColors(
                autoSync: true,
                profile: primaryColor,
                brightness: primaryColor,
                winLockLocked: primaryColor,
                winLockUnlocked: primaryColor
            )
        )
    }

    public static func normalizedGuid(_ raw: [UInt8]?, slot: Int) -> [UInt8] {
        if let raw, raw.count == 16, raw.contains(where: { $0 != 0 }) {
            return raw
        }
        return [
            0x41, 0x50, 0x45, 0x52, // APER
            0x4F, 0x4C, 0x4B, 0x37, // OLK7
            0x30, 0x4D, 0x4B, 0x32, // 0MK2
            0x00, 0x00, 0x00, UInt8(slot)
        ]
    }

    public static func normalizedHwId(_ raw: [UInt8]?, slot: Int) -> [UInt8] {
        if let raw, raw.count == 3, raw.contains(where: { $0 != 0 }) {
            return raw
        }
        return [0xB1, 0xA9, UInt8(slot)]
    }
}

// MARK: - Corsair NXP Binary Protocol Encoders & Decoders

/// Pure, verified protocol codecs derived statically from iCUE 4.33.138 `libLegacyProtocols.dylib`.
public enum NxpProtocol {
    public static let planarChannelByteCount = 168
    public static let staticRFilePaddedByteCount = 1024
    public static let profileIFileByteCount = 268
    public static let basicDFileByteCount = 13
    public static let advancedStaticDFileByteCount = 37
    public static let advancedGradientDFileByteCount = 553

    // MARK: HID Command Report Builders (64-byte Feature/Output Reports)

    public static func padReport(_ bytes: [UInt8]) -> [UInt8] {
        var pkt = [UInt8](repeating: 0, count: 64)
        for i in 0..<min(64, bytes.count) {
            pkt[i] = bytes[i]
        }
        return pkt
    }

    public static func operatingModePacket(software: Bool) -> [UInt8] {
        padReport([0x07, 0x04, software ? 0x02 : 0x01, 0x00])
    }

    public static func hardwareBrightnessPacket(_ level: NxpHardwareBrightness) -> [UInt8] {
        padReport([0x07, 0x05, 0x02, 0x00, level.rawValue])
    }

    public static func setupSoftwareLightingPacket() -> [UInt8] {
        padReport([0x07, 0x05, 0x08, 0x00, 0x01])
    }

    /// WinLock stays permanently disabled (`0x00`) on macOS so Option/Command are never locked.
    public static func winLockDisabledPacket() -> [UInt8] {
        padReport([0x07, 0x48, 0x00, 0x00])
    }

    public static func winLockColorPacket(slot: Int, locked: Bool, color: RGBColor) -> [UInt8] {
        padReport([0x07, 0x14, locked ? 0x06 : 0x07, 0x01, UInt8(max(1, min(3, slot))), color.r, color.g, color.b])
    }

    public static func pollingRatePacket(_ rate: NxpPollingRate) -> [UInt8] {
        padReport([0x07, 0x0A, 0x00, 0x00, rate.rawValue])
    }

    public static func profileSwitchIndicationPacket(color: RGBColor, durationSeconds: UInt8) -> [UInt8] {
        let sec = max(UInt8(1), min(UInt8(10), durationSeconds))
        return padReport([0x07, 0x13, 0xE0, 0x00, color.r, color.g, color.b, sec])
    }

    public static func setCurrentProfilePacket(slot0Based: UInt8) -> [UInt8] {
        padReport([0x07, 0x17, 0x0C, min(2, slot0Based)])
    }

    public static func commitProfileInfoPacket(slot0Based: UInt8, guid: [UInt8], hwId: [UInt8]) -> [UInt8] {
        var bytes: [UInt8] = [0x07, 0x15, min(2, slot0Based), 0x00]
        let normGuid = HardwareSlotProfile.normalizedGuid(guid, slot: Int(slot0Based) + 1)
        let normHwId = HardwareSlotProfile.normalizedHwId(hwId, slot: Int(slot0Based) + 1)
        bytes.append(contentsOf: normGuid.prefix(16))
        bytes.append(contentsOf: normHwId.prefix(3))
        bytes.append(0x01)
        return padReport(bytes)
    }

    /// Sends null GUID + zero hwId + flag `0x00` to clear a slot before rewriting files (iCUE `clearProfile`).
    public static func clearProfileInfoPacket(slot0Based: UInt8) -> [UInt8] {
        padReport([0x07, 0x15, min(2, slot0Based), 0x00])
    }

    public static func statusDescription(_ st: UInt8) -> String {
        switch st {
        case 0x00: return "Ok"
        case 0x01: return "CanNotCreate"
        case 0x02: return "NotOpened"
        case 0x03: return "NotClosed"
        case 0x04: return "NoContainer"
        case 0x05: return "ParameterError"
        case 0x06: return "WrongProfileNumber"
        case 0x07: return "WriteError"
        case 0x08: return "ReadError"
        case 0x09: return "CloseError"
        case 0x0A: return "StorageError"
        case 0x0B: return "StorageFull"
        case 0x0C: return "SyncInProgress"
        case 0x0D: return "SyncNotStarted"
        case 0xFE: return "HIDReadFailed"
        default: return String(format: "Status(0x%02X)", st)
        }
    }

    public static func deviceInfoRequestPacket() -> [UInt8] {
        padReport([0x0E, 0x01, 0x00, 0x00])
    }

    public static func maxBufferSizeRequestPacket() -> [UInt8] {
        padReport([0x0E, 0x17, 0x01, 0x00])
    }

    public static func profileGuidListRequestPacket() -> [UInt8] {
        padReport([0x0E, 0x17, 0x04, 0x00])
    }

    public static func openWritePacket(filename: String) -> [UInt8] {
        var bytes: [UInt8] = [0x07, 0x17, 0x05, 0x00]
        bytes.append(contentsOf: filename.utf8.prefix(59))
        return padReport(bytes)
    }

    public static func openReadPacket(filename: String) -> [UInt8] {
        var bytes: [UInt8] = [0x07, 0x17, 0x07, 0x00]
        bytes.append(contentsOf: filename.utf8.prefix(59))
        return padReport(bytes)
    }

    public static func currentFileSizeRequestPacket() -> [UInt8] {
        padReport([0x0E, 0x17, 0x03, 0x01])
    }

    public static func flushWriteChunkPacket() -> [UInt8] {
        padReport([0x07, 0x17, 0x09, 0x00])
    }

    public static func loadReadChunkPacket() -> [UInt8] {
        padReport([0x07, 0x17, 0x0A, 0x00])
    }

    public static func closeFilePacket() -> [UInt8] {
        padReport([0x07, 0x17, 0x08, 0x00])
    }

    public static func commitFlashPacket() -> [UInt8] {
        padReport([0x07, 0x17, 0x0E, 0x00])
    }

    public static func operationStatusRequestPacket() -> [UInt8] {
        padReport([0x0E, 0x17, 0x0D, 0x00])
    }

    public static func writeBufferPacket(packetIndex1Based: UInt8, payload: ArraySlice<UInt8>) -> [UInt8] {
        let clipped = payload.prefix(60)
        var bytes: [UInt8] = [0x7F, packetIndex1Based, UInt8(clipped.count), 0x00]
        bytes.append(contentsOf: clipped)
        return padReport(bytes)
    }

    public static func readBufferPacket(packetIndex1Based: UInt8, length: UInt8) -> [UInt8] {
        padReport([0xFF, packetIndex1Based, min(60, length), 0x00])
    }

    // MARK: Response Decoders

    private static func decodeBCDByte(_ byte: UInt8) -> Int {
        Int((byte >> 4) & 0x0F) * 10 + Int(byte & 0x0F)
    }

    public static func parseDeviceInfo(_ resp: [UInt8]) -> NxpDeviceInfo? {
        guard resp.count >= 24 else { return nil }
        let fwRaw = UInt16(resp[8]) | (UInt16(resp[9]) << 8)
        let blRaw = UInt16(resp[10]) | (UInt16(resp[11]) << 8)
        guard fwRaw != 0 || blRaw != 0 else { return nil }

        return NxpDeviceInfo(
            firmwareMajor: decodeBCDByte(UInt8(fwRaw >> 8)),
            firmwareMinor: decodeBCDByte(UInt8(fwRaw & 0xFF)),
            bootloaderMajor: decodeBCDByte(UInt8(blRaw >> 8)),
            bootloaderMinor: decodeBCDByte(UInt8(blRaw & 0xFF)),
            pollingRate: NxpPollingRate(rawValue: resp[16]) ?? .hz1000,
            layout: NxpHardwareLayout(rawValue: resp[23]) ?? .us
        )
    }

    public static func parseMaxBufferSize(_ resp: [UInt8]) -> Int {
        guard resp.count >= 16 else { return 300 }
        let raw = Int(UInt16(resp[14]) | (UInt16(resp[15]) << 8))
        guard raw >= 60 else { return 300 }
        return min(1024, raw)
    }

    public static func parseCurrentFileSize(_ resp: [UInt8]) -> Int? {
        guard resp.count >= 8 else { return nil }
        let size = Int(
            UInt32(resp[4])
                | (UInt32(resp[5]) << 8)
                | (UInt32(resp[6]) << 16)
                | (UInt32(resp[7]) << 24)
        )
        guard (1...65536).contains(size) else { return nil }
        return size
    }

    public static func parseProfileGuidList(_ resp: [UInt8]) -> [(guid: [UInt8], hwId: [UInt8])] {
        var result: [(guid: [UInt8], hwId: [UInt8])] = []
        guard resp.count >= 64 else { return result }
        for i in 0..<3 {
            let off = 4 + i * 20
            let guid = Array(resp[off..<(off + 16)])
            let hwId = Array(resp[(off + 16)..<(off + 19)])
            result.append((guid: guid, hwId: hwId))
        }
        return result
    }

    // MARK: Onboard Profile Binary File Builders

    public static func buildProfileDat() -> [UInt8] {
        [0x50, 0x00, 0x00, 0x00] // Container 'P', lockFlags = 0 (WinLock disabled on macOS)
    }

    public static func buildProfileMap() -> [UInt8] {
        [0x41, 0x00, 0x00, 0x00] // Empty action remap container
    }

    public static func buildProfileI(for profile: HardwareSlotProfile) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: profileIFileByteCount)
        bytes[0] = 0x49
        bytes[1] = 0x00

        let guid = HardwareSlotProfile.normalizedGuid(profile.guid, slot: profile.slot)
        for i in 0..<16 {
            bytes[2 + i] = guid[i]
        }

        let hwId = HardwareSlotProfile.normalizedHwId(profile.hwId, slot: profile.slot)
        for i in 0..<3 {
            bytes[18 + i] = hwId[i]
        }
        bytes[21] = 0x00

        // UTF-16LE profile name across bytes [22..<252] (max 114 code units + NUL)
        let utf16 = Array(profile.name.utf16.prefix(114))
        for (i, unit) in utf16.enumerated() {
            let offset = 22 + i * 2
            bytes[offset] = UInt8(unit & 0xFF)
            bytes[offset + 1] = UInt8((unit >> 8) & 0xFF)
        }

        let top = profile.topButtons.resolved(primary: profile.lighting.primaryColor)
        bytes[253] = top.profile.r; bytes[254] = top.profile.g; bytes[255] = top.profile.b
        bytes[256] = top.brightness.r; bytes[257] = top.brightness.g; bytes[258] = top.brightness.b
        bytes[259] = top.winLockLocked.r; bytes[260] = top.winLockLocked.g; bytes[261] = top.winLockLocked.b
        bytes[262] = top.winLockUnlocked.r; bytes[263] = top.winLockUnlocked.g; bytes[264] = top.winLockUnlocked.b
        bytes[265] = 0xFF
        bytes[266] = 0x00
        bytes[267] = 0x00
        return bytes
    }

    public static func parseProfileI(
        _ data: [UInt8]
    ) -> (guid: [UInt8], hwId: [UInt8], name: String, topButtons: TopButtonColors)? {
        guard data.count >= 265, data[0] == 0x49 else { return nil }
        let guid = Array(data[2..<18])
        let hwId = Array(data[18..<21])

        var codeUnits: [UInt16] = []
        var idx = 22
        while idx + 1 < 252 {
            let unit = UInt16(data[idx]) | (UInt16(data[idx + 1]) << 8)
            if unit == 0 { break }
            codeUnits.append(unit)
            idx += 2
        }
        let decodedName = String(utf16CodeUnits: codeUnits, count: codeUnits.count)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let pCol = RGBColor(r: data[253], g: data[254], b: data[255])
        let bCol = RGBColor(r: data[256], g: data[257], b: data[258])
        let wlOn = RGBColor(r: data[259], g: data[260], b: data[261])
        let wlOff = RGBColor(r: data[262], g: data[263], b: data[264])
        let allSame = (pCol == bCol && bCol == wlOn && wlOn == wlOff)

        return (
            guid: guid,
            hwId: hwId,
            name: decodedName,
            topButtons: TopButtonColors(
                autoSync: allSame,
                profile: pCol,
                brightness: bCol,
                winLockLocked: wlOn,
                winLockUnlocked: wlOff
            )
        )
    }

    // MARK: Lighting Binary File Builders (`lghtcnt.cnt`, `lght_XX.d/k/r`)

    private static func uint32LE(_ value: UInt32) -> [UInt8] {
        [
            UInt8(value & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 24) & 0xFF)
        ]
    }

    private static func readUInt32LE(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func makeStaticDFile() -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: advancedStaticDFileByteCount)
        bytes[0] = 0x07
        bytes[18] = 0x01
        return bytes
    }

    private static func makeKFile(hwpIndices: [UInt8]) -> [UInt8] {
        var bytes = uint32LE(UInt32(hwpIndices.count))
        bytes.append(contentsOf: hwpIndices)
        return bytes
    }

    private static func makeUniformRFile(count: Int, color: RGBColor) -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(max(staticRFilePaddedByteCount, count * 4))
        for _ in 0..<count {
            bytes.append(contentsOf: [color.r, color.g, color.b, 0xFF])
        }
        if bytes.count < staticRFilePaddedByteCount {
            bytes.append(contentsOf: [UInt8](repeating: 0, count: staticRFilePaddedByteCount - bytes.count))
        }
        return bytes
    }

    private static func makePerKeyRFile(colors: [RGBColor]) -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(max(staticRFilePaddedByteCount, colors.count * 4))
        for color in colors {
            bytes.append(contentsOf: [color.r, color.g, color.b, 0xFF])
        }
        if bytes.count < staticRFilePaddedByteCount {
            bytes.append(contentsOf: [UInt8](repeating: 0, count: staticRFilePaddedByteCount - bytes.count))
        }
        return bytes
    }

    public static func makeBasicEffectDFile(for config: HardwareLightingConfig) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: basicDFileByteCount)
        bytes[0] = config.mode.effectByte

        switch config.mode {
        case .rainbowWave:
            bytes[1] = config.speed.rawValue
            bytes[2] = 0x00
            bytes[3] = NxpEffectDirection.waveDirections.contains(config.direction) ? config.direction.rawValue : NxpEffectDirection.right.rawValue

        case .spiralRainbow:
            bytes[1] = config.speed.rawValue
            bytes[2] = 0x00
            bytes[3] = NxpEffectDirection.spiralDirections.contains(config.direction) ? config.direction.rawValue : NxpEffectDirection.clockwise.rawValue

        case .colorWave:
            bytes[1] = config.speed.rawValue
            bytes[2] = config.useRandomColors ? 0x01 : 0x03
            bytes[3] = NxpEffectDirection.waveDirections.contains(config.direction) ? config.direction.rawValue : NxpEffectDirection.right.rawValue
            if !config.useRandomColors {
                bytes[5] = config.primaryColor.r; bytes[6] = config.primaryColor.g; bytes[7] = config.primaryColor.b; bytes[8] = 0xFF
                bytes[9] = config.secondaryColor.r; bytes[10] = config.secondaryColor.g; bytes[11] = config.secondaryColor.b; bytes[12] = 0xFF
            }

        case .colorShift, .colorPulse, .visor, .rain, .typeLightingRipple:
            bytes[1] = config.speed.rawValue
            bytes[2] = config.useRandomColors ? 0x01 : 0x03
            if !config.useRandomColors {
                bytes[5] = config.primaryColor.r; bytes[6] = config.primaryColor.g; bytes[7] = config.primaryColor.b; bytes[8] = 0xFF
                bytes[9] = config.secondaryColor.r; bytes[10] = config.secondaryColor.g; bytes[11] = config.secondaryColor.b; bytes[12] = 0xFF
            }

        case .typeLightingKey:
            bytes[1] = 0x00
            bytes[2] = config.useRandomColors ? 0x01 : 0x03
            bytes[3] = 0x00
            bytes[4] = config.duration.rawValue
            if !config.useRandomColors {
                bytes[5] = config.primaryColor.r; bytes[6] = config.primaryColor.g; bytes[7] = config.primaryColor.b; bytes[8] = 0xFF
                bytes[9] = config.secondaryColor.r; bytes[10] = config.secondaryColor.g; bytes[11] = config.secondaryColor.b; bytes[12] = 0xFF
            }

        case .staticLighting, .gradient:
            break
        }
        return bytes
    }

    public static func makeAdvancedGradientDFile(for config: HardwareLightingConfig) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: advancedGradientDFileByteCount)
        bytes[0] = HardwareLightingMode.gradient.effectByte

        let clampedDuration = max(1.0, min(30.0, config.gradientDurationSeconds))
        let ticks = UInt16(clamping: Int((clampedDuration * 10.0).rounded()))
        bytes[21] = UInt8(ticks & 0xFF)
        bytes[22] = UInt8((ticks >> 8) & 0xFF)

        // TransitionPaletteStorage at offset 37: uint32_le(128) + 128 * [R, G, B, 0xFF]
        bytes[37] = 0x80
        var stops: [RGBColor] = [config.primaryColor, config.secondaryColor]
        if let third = config.tertiaryColor {
            stops.append(third)
        }
        stops.append(config.primaryColor) // seamless wrap

        let segmentCount = Double(stops.count - 1)
        for i in 0..<128 {
            let t = Double(i) / 127.0
            let scaled = t * segmentCount
            let idx = min(stops.count - 2, Int(scaled))
            let localT = scaled - Double(idx)
            let a = stops[idx]
            let b = stops[idx + 1]
            let off = 41 + i * 4
            bytes[off] = UInt8(clamping: Int((Double(a.r) + (Double(b.r) - Double(a.r)) * localT).rounded()))
            bytes[off + 1] = UInt8(clamping: Int((Double(a.g) + (Double(b.g) - Double(a.g)) * localT).rounded()))
            bytes[off + 2] = UInt8(clamping: Int((Double(a.b) + (Double(b.b) - Double(a.b)) * localT).rounded()))
            bytes[off + 3] = 0xFF
        }
        return bytes
    }

    /// Generates the complete NXP onboard file list for a single hardware slot.
    public static func buildProfileFiles(for profile: HardwareSlotProfile) -> [(name: String, data: [UInt8])] {
        var files: [(name: String, data: [UInt8])] = [
            ("PROFILE.DAT", buildProfileDat()),
            ("PROFILE.I", buildProfileI(for: profile)),
            ("PROFILE.MAP", buildProfileMap())
        ]

        let cfg = profile.lighting
        let flashable = K70KeyMap.flashableLeds // 113 non-protected LEDs sorted by UniversalKey::Id
        let allHwpIndices = flashable.compactMap(\.hwpIndex)

        switch cfg.mode {
        case .staticLighting:
            let resolvedPairs: [(hwp: UInt8, color: RGBColor)] = flashable.compactMap { led in
                guard let hwp = led.hwpIndex else { return nil }
                return (hwp, cfg.color(forLedId: led.id))
            }

            if !cfg.isPerKeyCustom {
                files.append(("lght_00.d", makeStaticDFile()))
                files.append(("lght_00.k", makeKFile(hwpIndices: allHwpIndices)))
                files.append(("lght_00.r", makeUniformRFile(count: allHwpIndices.count, color: cfg.primaryColor)))
                files.append(("lghtcnt.cnt", uint32LE(1)))
            } else {
                var groupedOrder: [RGBColor] = []
                var groupedKeys: [RGBColor: [UInt8]] = [:]
                for pair in resolvedPairs {
                    if groupedKeys[pair.color] == nil {
                        groupedOrder.append(pair.color)
                        groupedKeys[pair.color] = []
                    }
                    groupedKeys[pair.color]?.append(pair.hwp)
                }

                if groupedOrder.count <= 1 {
                    let onlyColor = groupedOrder.first ?? cfg.primaryColor
                    files.append(("lght_00.d", makeStaticDFile()))
                    files.append(("lght_00.k", makeKFile(hwpIndices: allHwpIndices)))
                    files.append(("lght_00.r", makeUniformRFile(count: allHwpIndices.count, color: onlyColor)))
                    files.append(("lghtcnt.cnt", uint32LE(1)))
                } else if groupedOrder.count <= 5 {
                    for (layerIndex, color) in groupedOrder.enumerated() {
                        let prefix = String(format: "lght_%02d", layerIndex)
                        let keys = groupedKeys[color] ?? []
                        files.append(("\(prefix).d", makeStaticDFile()))
                        files.append(("\(prefix).k", makeKFile(hwpIndices: keys)))
                        files.append(("\(prefix).r", makeUniformRFile(count: keys.count, color: color)))
                    }
                    files.append(("lghtcnt.cnt", uint32LE(UInt32(groupedOrder.count))))
                } else {
                    files.append(("lght_00.d", makeStaticDFile()))
                    files.append(("lght_00.k", makeKFile(hwpIndices: allHwpIndices)))
                    files.append(("lght_00.r", makePerKeyRFile(colors: resolvedPairs.map(\.color))))
                    files.append(("lghtcnt.cnt", uint32LE(1)))
                }
            }

        case .gradient:
            files.append(("lght_00.d", makeAdvancedGradientDFile(for: cfg)))
            files.append(("lght_00.k", makeKFile(hwpIndices: allHwpIndices)))
            files.append(("lghtcnt.cnt", uint32LE(1)))

        case .rainbowWave, .spiralRainbow, .colorShift, .colorPulse,
             .colorWave, .visor, .rain, .typeLightingKey, .typeLightingRipple:
            files.append(("lght_00.d", makeBasicEffectDFile(for: cfg)))
            files.append(("lght_00.k", makeKFile(hwpIndices: allHwpIndices)))
            files.append(("lghtcnt.cnt", uint32LE(1)))
        }

        return files
    }

    // MARK: Onboard Lighting File Parser (Flash Readback)

    public static func parseLightingFiles(
        _ files: [String: [UInt8]],
        fallbackPrimary: RGBColor = .aperolOrange
    ) -> HardwareLightingConfig? {
        guard let d0 = files["lght_00.d"], !d0.isEmpty else { return nil }

        let layerCount: Int = {
            if let cnt = files["lghtcnt.cnt"], cnt.count >= 4 {
                return max(1, min(16, Int(readUInt32LE(cnt, at: 0))))
            }
            return 1
        }()

        let effectByte = d0[0]

        // Static Lighting (Advanced 37B or Basic 13B)
        if effectByte == HardwareLightingMode.staticLighting.effectByte {
            if d0.count == basicDFileByteCount {
                let col = RGBColor(r: d0[5], g: d0[6], b: d0[7])
                return HardwareLightingConfig(mode: .staticLighting, primaryColor: col, isPerKeyCustom: false)
            }

            var perKey: [String: RGBColor] = [:]
            var colorCounts: [RGBColor: Int] = [:]
            for layerIdx in 0..<layerCount {
                let prefix = String(format: "lght_%02d", layerIdx)
                guard let kData = files["\(prefix).k"], kData.count >= 4,
                      let rData = files["\(prefix).r"] else { continue }
                let keyCount = Int(readUInt32LE(kData, at: 0))
                let usableCount = min(keyCount, kData.count - 4, rData.count / 4)
                for j in 0..<usableCount {
                    let hwp = kData[4 + j]
                    let rOff = j * 4
                    let col = RGBColor(r: rData[rOff], g: rData[rOff + 1], b: rData[rOff + 2])
                    colorCounts[col, default: 0] += 1
                    if let led = K70KeyMap.byHwpIndex[hwp], !led.isProtected {
                        perKey[led.id] = col
                    }
                }
            }

            let dominant = colorCounts.max(by: { $0.value < $1.value })?.key ?? fallbackPrimary
            let isUniform = colorCounts.count <= 1
            return HardwareLightingConfig(
                mode: .staticLighting,
                primaryColor: dominant,
                isPerKeyCustom: !isUniform,
                perKeyColors: isUniform ? [:] : perKey
            )
        }

        // Advanced Gradient (0x0B, 553B)
        if effectByte == HardwareLightingMode.gradient.effectByte, d0.count >= advancedGradientDFileByteCount {
            let ticks = UInt16(d0[21]) | (UInt16(d0[22]) << 8)
            let seconds = max(1.0, min(30.0, Double(ticks) / 10.0))
            let c1 = RGBColor(r: d0[41], g: d0[42], b: d0[43])
            let midOff = 41 + 64 * 4
            let c2 = RGBColor(r: d0[midOff], g: d0[midOff + 1], b: d0[midOff + 2])
            return HardwareLightingConfig(
                mode: .gradient,
                primaryColor: c1,
                secondaryColor: c2,
                gradientDurationSeconds: seconds
            )
        }

        // Basic Onboard Effects (13B)
        if let mode = HardwareLightingMode.fromBasicEffectByte(effectByte), d0.count >= basicDFileByteCount {
            let speed = NxpEffectSpeed(rawValue: d0[1]) ?? .medium
            let colorType = d0[2]
            let isRandom = (colorType == 0x01)
            let dir = NxpEffectDirection(rawValue: d0[3]) ?? (mode == .spiralRainbow ? .clockwise : .right)
            let duration = NxpEffectDuration(rawValue: d0[4]) ?? .medium
            let c1 = (colorType == 0x03) ? RGBColor(r: d0[5], g: d0[6], b: d0[7]) : fallbackPrimary
            let c2 = (colorType == 0x03) ? RGBColor(r: d0[9], g: d0[10], b: d0[11]) : .deepCyan

            return HardwareLightingConfig(
                mode: mode,
                primaryColor: c1,
                secondaryColor: c2,
                useRandomColors: isRandom,
                speed: speed,
                duration: duration,
                direction: dir
            )
        }

        return nil
    }

    // MARK: Live 16.8M Planar Streaming (168-Byte Channels + Dirty-Channel Diffing)

    public static func buildLivePlanarBuffers(
        for profile: HardwareSlotProfile
    ) -> (r: [UInt8], g: [UInt8], b: [UInt8]) {
        var rBuf = [UInt8](repeating: 0, count: planarChannelByteCount)
        var gBuf = [UInt8](repeating: 0, count: planarChannelByteCount)
        var bBuf = [UInt8](repeating: 0, count: planarChannelByteCount)

        let cfg = profile.lighting
        for led in K70KeyMap.flashableLeds {
            let col = cfg.color(forLedId: led.id)
            let idx = led.liveIndex
            if (0..<planarChannelByteCount).contains(idx) {
                rBuf[idx] = col.r
                gBuf[idx] = col.g
                bBuf[idx] = col.b
            }
        }

        // Write top 3 protected LEDs explicitly at live indices 125 (Profile), 137 (Brightness), 8 (WinLock)
        let top = profile.topButtons.resolved(primary: cfg.primaryColor)
        if let profileLed = K70KeyMap.byId["Key_Profile"] {
            rBuf[profileLed.liveIndex] = top.profile.r
            gBuf[profileLed.liveIndex] = top.profile.g
            bBuf[profileLed.liveIndex] = top.profile.b
        }
        if let brightLed = K70KeyMap.byId["Brightness"] {
            rBuf[brightLed.liveIndex] = top.brightness.r
            gBuf[brightLed.liveIndex] = top.brightness.g
            bBuf[brightLed.liveIndex] = top.brightness.b
        }
        if let winLockLed = K70KeyMap.byId["WinLock"] {
            rBuf[winLockLed.liveIndex] = top.winLockUnlocked.r
            gBuf[winLockLed.liveIndex] = top.winLockUnlocked.g
            bBuf[winLockLed.liveIndex] = top.winLockUnlocked.b
        }

        return (rBuf, gBuf, bBuf)
    }

    /// Emits `0x7F` data packets + `0x07 0x28` channel commits ONLY for RGB channels that changed.
    public static func buildLiveStreamingPackets(
        r: [UInt8],
        g: [UInt8],
        b: [UInt8],
        previous: (r: [UInt8], g: [UInt8], b: [UInt8])?
    ) -> [[UInt8]] {
        var dirty: [(channel: UInt8, buffer: [UInt8])] = []
        if previous == nil || previous?.r != r { dirty.append((1, r)) }
        if previous == nil || previous?.g != g { dirty.append((2, g)) }
        if previous == nil || previous?.b != b { dirty.append((3, b)) }

        guard !dirty.isEmpty else { return [] }

        var packets: [[UInt8]] = []
        for (offset, item) in dirty.enumerated() {
            let buf = item.buffer
            packets.append(writeBufferPacket(packetIndex1Based: 1, payload: buf[0..<min(60, buf.count)]))
            if buf.count > 60 {
                packets.append(writeBufferPacket(packetIndex1Based: 2, payload: buf[60..<min(120, buf.count)]))
            }
            if buf.count > 120 {
                packets.append(writeBufferPacket(packetIndex1Based: 3, payload: buf[120..<min(168, buf.count)]))
            }
            let finishFlag: UInt8 = (offset == dirty.count - 1) ? 0x02 : 0x01
            packets.append(padReport([0x07, 0x28, item.channel, 0x03, finishFlag, 0x00]))
        }
        return packets
    }
}
