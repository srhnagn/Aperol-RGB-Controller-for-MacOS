// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Aperol

import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct NxpProtocolTestsRunner {
    static func main() {
        testKeyMap()
        testProfileDatAndMap()
        testProfileIRoundTrip()
        testStaticUniformRoundTrip()
        testStaticMultiZoneAndPerKeyRoundTrip()
        testBasicEffectsAndRoundTrip()
        testAdvancedGradientRoundTrip()
        testDeviceInfoDecoder()
        testLivePlanarDirtyChannelDiffing()
        testWinLockDisabledPacket()
        testClearProfileAndStatusDescriptions()
        print("ALL 11 NXP PROTOCOL TEST SUITES PASSED ✓")
    }

    static func testKeyMap() {
        check(K70KeyMap.allLeds.count == 116, "Expected 116 total LEDs, got \(K70KeyMap.allLeds.count)")
        check(K70KeyMap.flashableLeds.count == 113, "Expected 113 flashable LEDs, got \(K70KeyMap.flashableLeds.count)")

        let protectedIds = Set(K70KeyMap.allLeds.filter(\.isProtected).map(\.id))
        check(protectedIds == ["Brightness", "WinLock", "Key_Profile"], "Unexpected protected LEDs: \(protectedIds)")

        let flashIds = Set(K70KeyMap.flashableLeds.map(\.id))
        check(!flashIds.contains("Brightness"), "Brightness must be excluded from flashableLeds")
        check(!flashIds.contains("WinLock"), "WinLock must be excluded from flashableLeds")
        check(!flashIds.contains("Key_Profile"), "Key_Profile must be excluded from flashableLeds")

        let flashHwp = Set(K70KeyMap.flashableLeds.compactMap(\.hwpIndex))
        check(!flashHwp.contains(93), "Protected Brightness hwpIndex 93 must not be in flashableLeds")
        check(!flashHwp.contains(96), "Protected WinLock hwpIndex 96 must not be in flashableLeds")

        check(K70KeyMap.byId["Escape"]?.liveIndex == 0 && K70KeyMap.byId["Escape"]?.hwpIndex == 0, "Escape mismatch")
        check(K70KeyMap.byId["WinLock"]?.liveIndex == 8 && K70KeyMap.byId["WinLock"]?.hwpIndex == 96, "WinLock mismatch")
        check(K70KeyMap.byId["Brightness"]?.liveIndex == 137 && K70KeyMap.byId["Brightness"]?.hwpIndex == 93, "Brightness mismatch")
        check(K70KeyMap.byId["Key_Profile"]?.liveIndex == 125 && K70KeyMap.byId["Key_Profile"]?.hwpIndex == nil, "Key_Profile mismatch")
        check(K70KeyMap.byId["Led_KeyboardTopLogo1"]?.liveIndex == 47 && K70KeyMap.byId["Led_KeyboardTopLogo1"]?.hwpIndex == 123, "Logo1 mismatch")
        check(K70KeyMap.byId["Led_KeyboardTopLogo2"]?.liveIndex == 59 && K70KeyMap.byId["Led_KeyboardTopLogo2"]?.hwpIndex == 131, "Logo2 mismatch")
        check(K70KeyMap.byId["NonUsBackslash"]?.liveIndex == 16 && K70KeyMap.byId["NonUsBackslash"]?.hwpIndex == 12, "NonUsBackslash mismatch")
        check(K70KeyMap.byId["NonUsTilde"]?.liveIndex == 114 && K70KeyMap.byId["NonUsTilde"]?.hwpIndex == 78, "NonUsTilde mismatch")
    }

    static func testProfileDatAndMap() {
        check(NxpProtocol.buildProfileDat() == [0x50, 0x00, 0x00, 0x00], "PROFILE.DAT mismatch")
        check(NxpProtocol.buildProfileMap() == [0x41, 0x00, 0x00, 0x00], "PROFILE.MAP mismatch")
    }

    static func testProfileIRoundTrip() {
        let customTop = TopButtonColors(
            autoSync: false,
            profile: RGBColor(r: 10, g: 20, b: 30),
            brightness: RGBColor(r: 40, g: 50, b: 60),
            winLockLocked: RGBColor(r: 70, g: 80, b: 90),
            winLockUnlocked: RGBColor(r: 100, g: 110, b: 120)
        )
        let profile = HardwareSlotProfile(
            slot: 2,
            name: "Özel Şablon İ",
            lighting: HardwareLightingConfig(primaryColor: .aperolOrange),
            topButtons: customTop
        )

        let raw = NxpProtocol.buildProfileI(for: profile)
        check(raw.count == 268, "PROFILE.I must be 268 bytes")
        check(raw[0] == 0x49 && raw[1] == 0x00, "PROFILE.I header mismatch")
        check(Array(raw[253...255]) == [10, 20, 30], "Profile button RGB offset mismatch")
        check(Array(raw[256...258]) == [40, 50, 60], "Brightness button RGB offset mismatch")
        check(Array(raw[259...261]) == [70, 80, 90], "WinLock locked RGB offset mismatch")
        check(Array(raw[262...264]) == [100, 110, 120], "WinLock unlocked RGB offset mismatch")
        check(raw[265] == 0xFF, "Sidelighting flag mismatch")

        let parsed = NxpProtocol.parseProfileI(raw)
        check(parsed != nil, "parseProfileI failed")
        check(parsed?.name == "Özel Şablon İ", "UTF-16LE Turkish name round-trip mismatch: \(parsed?.name ?? "")")
        check(parsed?.topButtons == customTop, "TopButtonColors round-trip mismatch")

        let syncedProfile = HardwareSlotProfile(
            slot: 1,
            name: "Uniform",
            lighting: HardwareLightingConfig(primaryColor: RGBColor(r: 12, g: 34, b: 56)),
            topButtons: TopButtonColors(autoSync: true, profile: .white, brightness: .white, winLockLocked: .white, winLockUnlocked: .white)
        )
        let rawSynced = NxpProtocol.buildProfileI(for: syncedProfile)
        check(Array(rawSynced[253...255]) == [12, 34, 56], "autoSync must force top button RGB to primary")
        check(NxpProtocol.parseProfileI(rawSynced)?.topButtons.autoSync == true, "Parsed autoSync mismatch")
    }

    static func testStaticUniformRoundTrip() {
        let color = RGBColor(r: 242, g: 101, b: 34)
        let profile = HardwareSlotProfile(
            slot: 1,
            name: "Aperol",
            lighting: HardwareLightingConfig(mode: .staticLighting, primaryColor: color, isPerKeyCustom: false)
        )
        let files = Dictionary(uniqueKeysWithValues: NxpProtocol.buildProfileFiles(for: profile))
        check(files["lghtcnt.cnt"] == [1, 0, 0, 0], "Uniform lghtcnt.cnt mismatch")

        let d0 = files["lght_00.d"] ?? []
        check(d0.count == 37 && d0[0] == 0x07 && d0[18] == 0x01, "Static lght_00.d mismatch")

        let k0 = files["lght_00.k"] ?? []
        check(k0.count == 4 + 113, "lght_00.k must be 117 bytes, got \(k0.count)")
        let kIndices = Array(k0.dropFirst(4))
        check(!kIndices.contains(93) && !kIndices.contains(96), "Protected LEDs leaked into lght_00.k")

        let r0 = files["lght_00.r"] ?? []
        check(r0.count == 1024, "lght_00.r must be 1024 bytes")
        check(Array(r0[0..<4]) == [242, 101, 34, 0xFF], "r0 first entry mismatch")
        check(Array(r0[(113 * 4)..<1024]).allSatisfy { $0 == 0 }, "r0 trailing padding must be zero")

        let parsed = NxpProtocol.parseLightingFiles(files)
        check(parsed?.mode == .staticLighting && parsed?.isPerKeyCustom == false, "Parsed static uniform mode mismatch")
        check(parsed?.primaryColor == color, "Parsed static uniform color mismatch")
    }

    static func testStaticMultiZoneAndPerKeyRoundTrip() {
        // 3 colors -> 3 layers
        var zoneColors: [String: RGBColor] = [:]
        let wasdCol = RGBColor(r: 0, g: 255, b: 200)
        let arrowCol = RGBColor(r: 255, g: 40, b: 80)
        let baseCol = RGBColor(r: 30, g: 30, b: 30)
        for id in K70KeyMap.ids(in: .wasd) { zoneColors[id] = wasdCol }
        for id in K70KeyMap.ids(in: .arrows) { zoneColors[id] = arrowCol }

        let zoneProfile = HardwareSlotProfile(
            slot: 2,
            lighting: HardwareLightingConfig(mode: .staticLighting, primaryColor: baseCol, isPerKeyCustom: true, perKeyColors: zoneColors)
        )
        let zoneFiles = Dictionary(uniqueKeysWithValues: NxpProtocol.buildProfileFiles(for: zoneProfile))
        check(zoneFiles["lghtcnt.cnt"] == [3, 0, 0, 0], "Expected 3 layers for 3 colors")
        let parsedZone = NxpProtocol.parseLightingFiles(zoneFiles)
        check(parsedZone?.isPerKeyCustom == true, "Multi-zone must parse with isPerKeyCustom=true")
        check(parsedZone?.perKeyColors["W"] == wasdCol, "WASD round-trip mismatch")
        check(parsedZone?.perKeyColors["UpArrow"] == arrowCol, "Arrow round-trip mismatch")
        check(parsedZone?.perKeyColors["Escape"] == baseCol, "Base key round-trip mismatch")

        // 8 distinct colors -> single layer per-key
        var richColors: [String: RGBColor] = [:]
        let testKeys = ["Escape", "Q", "W", "E", "R", "T", "Y", "U"]
        for (i, kid) in testKeys.enumerated() {
            richColors[kid] = RGBColor(r: UInt8(10 + i * 25), g: UInt8(200 - i * 15), b: UInt8(50 + i * 10))
        }
        let richProfile = HardwareSlotProfile(
            slot: 3,
            lighting: HardwareLightingConfig(mode: .staticLighting, primaryColor: baseCol, isPerKeyCustom: true, perKeyColors: richColors)
        )
        let richFiles = Dictionary(uniqueKeysWithValues: NxpProtocol.buildProfileFiles(for: richProfile))
        check(richFiles["lghtcnt.cnt"] == [1, 0, 0, 0], "6+ distinct colors should fold into 1 layer")
        check((richFiles["lght_00.r"]?.count ?? 0) == 1024, "Per-key r file must be 1024 bytes")
        let parsedRich = NxpProtocol.parseLightingFiles(richFiles)
        for (kid, col) in richColors {
            check(parsedRich?.perKeyColors[kid] == col, "Per-key round-trip mismatch for \(kid)")
        }
    }

    static func testBasicEffectsAndRoundTrip() {
        let modes: [HardwareLightingMode] = [
            .rainbowWave, .spiralRainbow, .colorShift, .colorPulse,
            .colorWave, .visor, .rain, .typeLightingKey, .typeLightingRipple
        ]

        for mode in modes {
            let dir: NxpEffectDirection = (mode == .spiralRainbow) ? .counterClockwise : .up
            let cfg = HardwareLightingConfig(
                mode: mode,
                primaryColor: RGBColor(r: 255, g: 80, b: 10),
                secondaryColor: RGBColor(r: 10, g: 120, b: 255),
                useRandomColors: (mode == .rain),
                speed: .fast,
                duration: .long,
                direction: dir
            )
            let files = Dictionary(uniqueKeysWithValues: NxpProtocol.buildProfileFiles(for: HardwareSlotProfile(slot: 1, lighting: cfg)))
            check(files["lght_00.k"]?.count == 4 + K70KeyMap.flashableLeds.count && files["lght_00.r"] == nil, "\(mode.rawValue) must emit 117-byte lght_00.k and no .r file")
            let d = files["lght_00.d"] ?? []
            check(d.count == 13 && d[0] == mode.effectByte, "\(mode.rawValue) lght_00.d header mismatch")

            if mode == .typeLightingKey {
                check(d[1] == 0 && d[4] == NxpEffectDuration.long.rawValue, "TypeLightingKey duration offset mismatch")
            } else {
                check(d[1] == NxpEffectSpeed.fast.rawValue, "\(mode.rawValue) speed mismatch")
            }

            let parsed = NxpProtocol.parseLightingFiles(files)
            check(parsed?.mode == mode, "Parsed mode mismatch for \(mode.rawValue)")
            if mode.supportsTwoColorOrRandom {
                check(parsed?.useRandomColors == cfg.useRandomColors, "Random flag mismatch for \(mode.rawValue)")
                if !cfg.useRandomColors {
                    check(parsed?.primaryColor == cfg.primaryColor && parsed?.secondaryColor == cfg.secondaryColor, "Effect colors mismatch for \(mode.rawValue)")
                }
            }
        }
    }

    static func testAdvancedGradientRoundTrip() {
        let cfg = HardwareLightingConfig(
            mode: .gradient,
            primaryColor: RGBColor(r: 255, g: 0, b: 0),
            secondaryColor: RGBColor(r: 0, g: 0, b: 255),
            gradientDurationSeconds: 7.5
        )
        let files = Dictionary(uniqueKeysWithValues: NxpProtocol.buildProfileFiles(for: HardwareSlotProfile(slot: 1, lighting: cfg)))
        let d = files["lght_00.d"] ?? []
        check(d.count == 553 && d[0] == 0x0B, "Gradient lght_00.d must be 553 bytes with type 0x0B")
        check(d[21] == 75 && d[22] == 0, "Gradient ticks for 7.5s must be 75")
        check(d[37] == 0x80 && d[38] == 0, "Palette size must be 128")
        check(files["lght_00.k"]?.count == 117 && files["lght_00.r"] == nil, "Gradient needs .k but no .r")

        let parsed = NxpProtocol.parseLightingFiles(files)
        check(parsed?.mode == .gradient, "Parsed gradient mode mismatch")
        check(abs((parsed?.gradientDurationSeconds ?? 0) - 7.5) < 0.05, "Gradient duration round-trip mismatch")
    }

    static func testDeviceInfoDecoder() {
        var resp = [UInt8](repeating: 0, count: 64)
        resp[8] = 0x24; resp[9] = 0x03   // FW 0x0324 -> 3.24
        resp[10] = 0x11; resp[11] = 0x00 // BL 0x0011 -> 0.11
        resp[16] = 1                     // 1000 Hz
        resp[23] = 1                     // UK ISO

        let info = NxpProtocol.parseDeviceInfo(resp)
        check(info?.firmwareVersionString == "3.24", "FW decode mismatch: \(info?.firmwareVersionString ?? "nil")")
        check(info?.bootloaderVersionString == "0.11", "BL decode mismatch: \(info?.bootloaderVersionString ?? "nil")")
        check(info?.pollingRate == .hz1000, "Polling rate decode mismatch")
        check(info?.layout == .ukIso, "Layout decode mismatch")
    }

    static func testLivePlanarDirtyChannelDiffing() {
        let p1 = HardwareSlotProfile(slot: 1, lighting: HardwareLightingConfig(primaryColor: RGBColor(r: 200, g: 50, b: 10)))
        let b1 = NxpProtocol.buildLivePlanarBuffers(for: p1)
        check(b1.r[0] == 200 && b1.g[0] == 50 && b1.b[0] == 10, "Escape live channel color mismatch")
        check(b1.r[125] == 200 && b1.r[137] == 200 && b1.r[8] == 200, "Protected LEDs live indices mismatch")

        let firstPkts = NxpProtocol.buildLiveStreamingPackets(r: b1.r, g: b1.g, b: b1.b, previous: nil)
        check(firstPkts.count == 12, "Full frame must emit 12 packets (3 channels x 4 pkts)")
        check(firstPkts[3][4] == 0x01 && firstPkts[7][4] == 0x01 && firstPkts[11][4] == 0x02, "Only final dirty commit must set finish=2")

        let samePkts = NxpProtocol.buildLiveStreamingPackets(r: b1.r, g: b1.g, b: b1.b, previous: b1)
        check(samePkts.isEmpty, "Identical frame must emit 0 packets")

        let p2 = HardwareSlotProfile(slot: 1, lighting: HardwareLightingConfig(primaryColor: RGBColor(r: 255, g: 50, b: 10)))
        let b2 = NxpProtocol.buildLivePlanarBuffers(for: p2)
        let redOnlyPkts = NxpProtocol.buildLiveStreamingPackets(r: b2.r, g: b2.g, b: b2.b, previous: b1)
        check(redOnlyPkts.count == 4, "Red-only change must emit 4 packets")
        check(redOnlyPkts[3][2] == 1 && redOnlyPkts[3][4] == 0x02, "Red-only commit must target ch 1 with finish=2")
    }

    static func testWinLockDisabledPacket() {
        let pkt = NxpProtocol.winLockDisabledPacket()
        check(pkt.count == 64 && Array(pkt[0..<4]) == [0x07, 0x48, 0x00, 0x00], "WinLock disable packet mismatch")
    }

    static func testClearProfileAndStatusDescriptions() {
        let clr = NxpProtocol.clearProfileInfoPacket(slot0Based: 2)
        check(clr.count == 64 && Array(clr[0..<4]) == [0x07, 0x15, 0x02, 0x00], "clearProfile header mismatch")
        check(Array(clr[4..<24]).allSatisfy { $0 == 0 }, "clearProfile payload & flag byte 23 must be 0x00")

        let commit = NxpProtocol.commitProfileInfoPacket(slot0Based: 2, guid: [], hwId: [])
        check(commit[23] == 0x01, "commitProfileInfo flag byte 23 must be 0x01")
        check(NxpProtocol.statusDescription(0x00) == "Ok", "statusDescription 0x00 mismatch")
        check(NxpProtocol.statusDescription(0x01) == "CanNotCreate", "statusDescription 0x01 mismatch")
        check(NxpProtocol.statusDescription(0x03) == "NotClosed", "statusDescription 0x03 mismatch")
        check(NxpProtocol.statusDescription(0x04) == "NoContainer", "statusDescription 0x04 mismatch")
        check(NxpProtocol.statusDescription(0x0C) == "SyncInProgress", "statusDescription 0x0C mismatch")
        check(NxpProtocol.statusDescription(0x0D) == "SyncNotStarted", "statusDescription 0x0D mismatch")
    }
}
