// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Aperol

import AppKit
import SwiftUI

private enum AperolTab: String, CaseIterable {
    case lighting = "Lighting"
    case topButtons = "Top Buttons"
    case hardware = "Hardware"
}

@MainActor
private final class AperolUIState: ObservableObject {
    @Published var selectedTab: AperolTab = .lighting
    @Published var brushRGB: RGBColor = .aperolOrange
    @Published var hexInput: String = "#F26522"
    @Published var slotNameDraft: String = "Slot 1"
    @Published var showRebuildConfirmation: Bool = false
    @Published var renamingPreset: ColorPreset? = nil
    @Published var renameDraft: String = ""
    @Published var isHoveringHardwareMode: Bool = false
}

public struct ContentView: View {
    @StateObject private var service = AperolK70Service.shared
    @StateObject private var ui = AperolUIState()

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            slotIdentityRow
                .padding(.horizontal, 18)
                .padding(.top, 10)

            tabPicker
                .padding(.horizontal, 18)
                .padding(.top, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch ui.selectedTab {
                    case .lighting:
                        lightingTab
                    case .topButtons:
                        topButtonsTab
                    case .hardware:
                        hardwareTab
                    }
                }
                .padding(18)
            }

            Divider().overlay(Color.white.opacity(0.08))
            footerActionBar
        }
        .background(Color(white: 0.085))
        .onAppear {
            syncLocalDraftsFromActiveSlot()
        }
        .onChange(of: service.activeSlot) { _, _ in
            syncLocalDraftsFromActiveSlot()
        }
        .onChange(of: service.currentSlotProfile) { _, updated in
            if updated.loadedFromKeyboard {
                syncLocalDraftsFromActiveSlot()
            }
        }
        .alert("Rebuild All 3 Hardware Slots?", isPresented: $ui.showRebuildConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Rebuild All 3 Slots", role: .destructive) {
                service.rebuildAllThreeSlots()
            }
        } message: {
            Text("Rewrites Slot 1, Slot 2, and Slot 3 in keyboard SPI NOR flash sequentially. Normally only saving the active slot is needed.")
        }
        .alert("Rename Preset", isPresented: Binding(
            get: { ui.renamingPreset != nil },
            set: { if !$0 { ui.renamingPreset = nil } }
        )) {
            TextField("Preset Name", text: $ui.renameDraft)
            Button("Cancel", role: .cancel) { ui.renamingPreset = nil }
            Button("Save") {
                if let preset = ui.renamingPreset, !ui.renameDraft.trimmingCharacters(in: .whitespaces).isEmpty {
                    service.renamePreset(id: preset.id, name: ui.renameDraft.trimmingCharacters(in: .whitespaces))
                }
                ui.renamingPreset = nil
            }
        }
    }

    // MARK: - Top Header & Identity

    private var topHeaderBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("Aperol")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)

                    Circle()
                        .fill(service.isConnected ? Color.green : Color.orange.opacity(0.75))
                        .frame(width: 7, height: 7)

                    Text(connectionSummary)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.62))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                ForEach(1...3, id: \.self) { slot in
                    slotPill(slot: slot)
                }

                Button {
                    service.syncFromKeyboard()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .foregroundColor(.white.opacity(service.isConnected ? 0.85 : 0.35))
                }
                .buttonStyle(.plain)
                .disabled(!service.isConnected || service.isBusy)
                .help("Sync slots & device info from keyboard flash")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 10)
        .background(Color(white: 0.065))
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color.white.opacity(0.08)),
            alignment: .bottom
        )
    }

    private func slotPill(slot: Int) -> some View {
        let profile = service.slots[slot] ?? HardwareSlotProfile.defaultSlot(slot, primaryColor: .aperolOrange)
        let isActive = (service.activeSlot == slot)

        return Button {
            service.switchToSlot(slot)
        } label: {
            HStack(spacing: 5) {
                if profile.lighting.mode == .rainbowWave || profile.lighting.mode == .spiralRainbow {
                    Circle()
                        .fill(
                            AngularGradient(
                                colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red],
                                center: .center
                            )
                        )
                        .frame(width: 8, height: 8)
                } else {
                    Circle()
                        .fill(profile.lighting.primaryColor.swiftUIColor)
                        .frame(width: 8, height: 8)
                }

                Text("M\(slot)")
                    .font(.system(size: 11, weight: isActive ? .bold : .medium, design: .monospaced))
                    .foregroundColor(isActive ? .white : .white.opacity(0.65))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(isActive ? Color.white.opacity(0.14) : Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(isActive ? Color.white.opacity(0.35) : Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(service.isBusy)
    }

    private var slotIdentityRow: some View {
        HStack(spacing: 10) {
            Text("SLOT \(service.activeSlot)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.55))

            TextField("Onboard Profile Name", text: $ui.slotNameDraft)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.white.opacity(0.09), lineWidth: 1)
                )
                .onChange(of: ui.slotNameDraft) { _, newValue in
                    if newValue != service.currentSlotProfile.name {
                        service.updateActiveSlotName(newValue)
                    }
                }

            Spacer()

            let synced = service.currentSlotProfile.loadedFromKeyboard
            Text(synced ? "Synced with Flash" : "Modified")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background((synced ? Color.green : Color.orange).opacity(0.14))
                .foregroundColor(synced ? Color.green.opacity(0.9) : Color.orange.opacity(0.95))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }

    private var tabPicker: some View {
        Picker("", selection: $ui.selectedTab) {
            ForEach(AperolTab.allCases, id: \.self) { tab in
                Text(tab.rawValue).tag(tab)
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Tab 1: Lighting

    private var lightingTab: some View {
        let profile = service.currentSlotProfile
        let cfg = profile.lighting

        return VStack(alignment: .leading, spacing: 14) {
            KeyboardCanvasView(
                lighting: cfg,
                topButtons: profile.topButtons,
                isISO: service.effectiveLayout.isISO,
                brightness: service.hardwareBrightness.scalar,
                onPaintLed: { ledId in
                    if let led = K70KeyMap.byId[ledId], led.isProtected {
                        ui.selectedTab = .topButtons
                        return
                    }
                    service.paintLed(id: ledId, color: ui.brushRGB)
                },
                onPaintZone: { zone in
                    service.paintZone(zone, color: ui.brushRGB)
                }
            )

            lightingBrightnessCard

            sectionCard {
                HStack {
                    Text("Onboard Lighting Mode")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.88))

                    Spacer()

                    Picker("", selection: Binding(
                        get: { cfg.mode },
                        set: { newMode in
                            service.updateActiveLighting { l in
                                l.mode = newMode
                                if newMode == .spiralRainbow && !NxpEffectDirection.spiralDirections.contains(l.direction) {
                                    l.direction = .clockwise
                                } else if (newMode == .rainbowWave || newMode == .colorWave) && !NxpEffectDirection.waveDirections.contains(l.direction) {
                                    l.direction = .right
                                }
                            }
                        }
                    )) {
                        ForEach(HardwareLightingMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 210)
                }

                if cfg.mode == .staticLighting {
                    staticLightingControls(cfg: cfg)
                } else {
                    effectControls(cfg: cfg)
                }
            }
        }
    }

    @ViewBuilder
    private func staticLightingControls(cfg: HardwareLightingConfig) -> some View {
        Divider().overlay(Color.white.opacity(0.08))

        HStack(spacing: 12) {
            Picker("Scope", selection: Binding(
                get: { cfg.isPerKeyCustom },
                set: { perKey in
                    service.updateActiveLighting { l in
                        l.isPerKeyCustom = perKey
                    }
                }
            )) {
                Text("Uniform All Keys").tag(false)
                Text("Per-Key Custom").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 240)

            Spacer()

            Button("Fill All Uniform") {
                service.fillAllUniform(color: ui.brushRGB)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }

        HStack(spacing: 10) {
            Text(cfg.isPerKeyCustom ? "Brush Color" : "All-Keys Color")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.75))

            Spacer()

            ColorPicker("", selection: Binding(
                get: { ui.brushRGB.swiftUIColor },
                set: { newColor in
                    let rgb = RGBColor(swiftUIColor: newColor)
                    ui.brushRGB = rgb
                    ui.hexInput = rgb.hexString
                    if !cfg.isPerKeyCustom {
                        service.fillAllUniform(color: rgb)
                    }
                }
            ), supportsOpacity: false)
            .labelsHidden()

            TextField("#RRGGBB", text: $ui.hexInput)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .frame(width: 78)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .onSubmit {
                    if let parsed = RGBColor(hex: ui.hexInput) {
                        ui.brushRGB = parsed
                        ui.hexInput = parsed.hexString
                        if !cfg.isPerKeyCustom {
                            service.fillAllUniform(color: parsed)
                        }
                    }
                }

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(ui.brushRGB.hexString, forType: .string)
                service.copiedHex = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    service.copiedHex = false
                }
            } label: {
                Image(systemName: service.copiedHex ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.75))
            }
            .buttonStyle(.plain)
            .help("Copy Hex")
        }

        // Presets strip
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Saved Presets")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.55))
                Spacer()
                Button {
                    service.addCurrentColorAsPreset()
                } label: {
                    Label("Save Current", systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.75))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(service.presets) { preset in
                        Button {
                            let rgb = preset.rgb
                            ui.brushRGB = rgb
                            ui.hexInput = rgb.hexString
                            if !cfg.isPerKeyCustom {
                                service.fillAllUniform(color: rgb)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(preset.color)
                                    .frame(width: 10, height: 10)
                                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.5))
                                Text(preset.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.white.opacity(0.85))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(Color.white.opacity(0.09), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Rename") {
                                ui.renameDraft = preset.name
                                ui.renamingPreset = preset
                            }
                            Button("Delete", role: .destructive) {
                                service.deletePreset(id: preset.id)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func effectControls(cfg: HardwareLightingConfig) -> some View {
        Divider().overlay(Color.white.opacity(0.08))

        if cfg.mode.supportsSpeed {
            HStack {
                Text("Speed")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                Picker("", selection: Binding(
                    get: { cfg.speed },
                    set: { s in service.updateActiveLighting { $0.speed = s } }
                )) {
                    ForEach(NxpEffectSpeed.allCases, id: \.self) { s in
                        Text(s.displayName).tag(s)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
            }
        }

        if cfg.mode.supportsDurationStep {
            HStack {
                Text("Key Fade Duration")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                Picker("", selection: Binding(
                    get: { cfg.duration },
                    set: { d in service.updateActiveLighting { $0.duration = d } }
                )) {
                    ForEach(NxpEffectDuration.allCases, id: \.self) { d in
                        Text(d.displayName).tag(d)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
            }
        }

        if cfg.mode.supportsWaveDirection {
            HStack {
                Text("Direction")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                Picker("", selection: Binding(
                    get: { cfg.direction },
                    set: { d in service.updateActiveLighting { $0.direction = d } }
                )) {
                    ForEach(NxpEffectDirection.waveDirections, id: \.self) { d in
                        Text(d.displayName).tag(d)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 250)
            }
        }

        if cfg.mode.supportsSpiralDirection {
            HStack {
                Text("Rotation")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                Picker("", selection: Binding(
                    get: { cfg.direction },
                    set: { d in service.updateActiveLighting { $0.direction = d } }
                )) {
                    ForEach(NxpEffectDirection.spiralDirections, id: \.self) { d in
                        Text(d.displayName).tag(d)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
            }
        }

        if cfg.mode.supportsTwoColorOrRandom {
            HStack {
                Text("Palette")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                Picker("", selection: Binding(
                    get: { cfg.useRandomColors },
                    set: { rnd in service.updateActiveLighting { $0.useRandomColors = rnd } }
                )) {
                    Text("Custom 2-Color").tag(false)
                    Text("Random Colors").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
            }

            if !cfg.useRandomColors {
                HStack(spacing: 16) {
                    colorBindingRow(title: "Color 1", rgb: cfg.primaryColor) { col in
                        service.updateActiveLighting { $0.primaryColor = col }
                    }
                    colorBindingRow(title: "Color 2", rgb: cfg.secondaryColor) { col in
                        service.updateActiveLighting { $0.secondaryColor = col }
                    }
                }
            }
        }

        if cfg.mode == .gradient {
            HStack(spacing: 16) {
                colorBindingRow(title: "Stop 1", rgb: cfg.primaryColor) { col in
                    service.updateActiveLighting { $0.primaryColor = col }
                }
                colorBindingRow(title: "Stop 2", rgb: cfg.secondaryColor) { col in
                    service.updateActiveLighting { $0.secondaryColor = col }
                }
                if let third = cfg.tertiaryColor {
                    colorBindingRow(title: "Stop 3", rgb: third) { col in
                        service.updateActiveLighting { $0.tertiaryColor = col }
                    }
                }
            }

            HStack {
                Toggle("3rd Color Stop", isOn: Binding(
                    get: { cfg.tertiaryColor != nil },
                    set: { enabled in
                        service.updateActiveLighting { $0.tertiaryColor = enabled ? .white : nil }
                    }
                ))
                .font(.system(size: 11))

                Spacer()

                Text(String(format: "Cycle: %.1fs", cfg.gradientDurationSeconds))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.white.opacity(0.7))

                Slider(
                    value: Binding(
                        get: { cfg.gradientDurationSeconds },
                        set: { sec in service.updateActiveLighting { $0.gradientDurationSeconds = sec } }
                    ),
                    in: 1.0...20.0,
                    step: 0.5
                )
                .frame(width: 170)
            }
        }

        Text("Runs directly on the keyboard MCU (0% macOS CPU) once written via Save Slot \(service.activeSlot).")
            .font(.system(size: 11))
            .foregroundColor(.white.opacity(0.5))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var lightingBrightnessCard: some View {
        let accent = Color(red: 242.0 / 255.0, green: 101.0 / 255.0, blue: 34.0 / 255.0)

        return sectionCard {
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: service.hardwareBrightness == .off ? "sun.min" : "sun.max.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(service.hardwareBrightness == .off ? .white.opacity(0.45) : accent)
                    Text("Brightness")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.88))
                }
                .fixedSize()

                Slider(
                    value: Binding(
                        get: { Double(service.hardwareBrightness.rawValue) },
                        set: { newVal in
                            let step = UInt8(max(0, min(3, Int(newVal.rounded()))))
                            if let level = NxpHardwareBrightness(rawValue: step), level != service.hardwareBrightness {
                                service.applyHardwareBrightness(level)
                            }
                        }
                    ),
                    in: 0...3,
                    step: 1
                )
                .tint(accent)

                HStack(spacing: 4) {
                    ForEach(NxpHardwareBrightness.allCases, id: \.self) { level in
                        let selected = (service.hardwareBrightness == level)
                        Button(level.shortLabel) {
                            service.applyHardwareBrightness(level)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: selected ? .bold : .medium, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(selected ? accent.opacity(0.24) : Color.white.opacity(0.05))
                        .foregroundColor(selected ? .white : .white.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(selected ? accent.opacity(0.7) : Color.white.opacity(0.08), lineWidth: 1)
                        )
                    }
                }
                .fixedSize()
            }
        }
    }

    // MARK: - Tab 2: Top Buttons

    private var topButtonsTab: some View {
        let profile = service.currentSlotProfile
        let top = profile.topButtons

        return VStack(alignment: .leading, spacing: 14) {
            sectionCard {
                Toggle(isOn: Binding(
                    get: { top.autoSync },
                    set: { auto in
                        service.updateActiveTopButtons { t in
                            t.autoSync = auto
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Auto-Sync Top 3 Buttons with Primary Color")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Keeps Profile, Brightness, and WinLock LEDs identical to the rest of the keyboard.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
            }

            sectionCard {
                HStack {
                    Text("Individual Top-Button LEDs (`PROFILE.I`)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.88))
                    Spacer()
                    Button("Match Primary Color") {
                        let primary = profile.lighting.primaryColor
                        service.updateActiveTopButtons { t in
                            t.profile = primary
                            t.brightness = primary
                            t.winLockLocked = primary
                            t.winLockUnlocked = primary
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(top.autoSync)
                }

                let resolved = top.resolved(primary: profile.lighting.primaryColor)
                VStack(spacing: 10) {
                    topButtonRow(title: "Profile Switch Button", rgb: resolved.profile, disabled: top.autoSync) { col in
                        service.updateActiveTopButtons { $0.profile = col }
                    }
                    topButtonRow(title: "Brightness Button", rgb: resolved.brightness, disabled: top.autoSync) { col in
                        service.updateActiveTopButtons { $0.brightness = col }
                    }
                    topButtonRow(title: "WinLock (Locked State)", rgb: resolved.winLockLocked, disabled: top.autoSync) { col in
                        service.updateActiveTopButtons { $0.winLockLocked = col }
                    }
                    topButtonRow(title: "WinLock (Unlocked / macOS Active)", rgb: resolved.winLockUnlocked, disabled: top.autoSync) { col in
                        service.updateActiveTopButtons { $0.winLockUnlocked = col }
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Hardware Settings

    private var hardwareTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hardware Brightness")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("Native 4-step backlight controller (0%, 33%, 66%, 100%).")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Picker("", selection: Binding(
                        get: { service.hardwareBrightness },
                        set: { service.applyHardwareBrightness($0) }
                    )) {
                        ForEach(NxpHardwareBrightness.allCases, id: \.self) { level in
                            Text(level.shortLabel).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("USB Polling Rate")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("Applies immediately; keyboard briefly re-enumerates USB.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Picker("", selection: Binding(
                        get: { service.pollingRate },
                        set: { service.applyPollingRate($0) }
                    )) {
                        ForEach(NxpPollingRate.allCases, id: \.self) { rate in
                            Text(rate.displayName).tag(rate)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 280)
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keyboard Visual Layout")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("Auto uses MCU-reported layout; uniform lighting always writes ISO keys too.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Picker("", selection: Binding(
                        get: { service.layoutOverride },
                        set: { service.layoutOverride = $0 }
                    )) {
                        Text("Auto").tag(NxpHardwareLayout?.none)
                        Text("ANSI (US)").tag(NxpHardwareLayout?.some(.us))
                        Text("ISO (UK/TR/EU)").tag(NxpHardwareLayout?.some(.ukIso))
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 260)
                }
            }

            sectionCard {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Profile Switch Flash Indication")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("Briefly flashes hardware LEDs to confirm profile switches.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    ColorPicker("", selection: Binding(
                        get: { service.profileSwitchIndicatorColor.swiftUIColor },
                        set: { service.profileSwitchIndicatorColor = RGBColor(swiftUIColor: $0) }
                    ), supportsOpacity: false)
                    .labelsHidden()

                    Stepper("\(service.profileSwitchIndicatorSeconds)s", value: $service.profileSwitchIndicatorSeconds, in: 1...5)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(width: 85)

                    Button("Test Flash") {
                        service.triggerProfileSwitchIndicator()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!service.isConnected || service.isBusy)
                }
            }

            sectionCard {
                HStack {
                    Image(systemName: "lock.open.fill")
                        .foregroundColor(.green.opacity(0.85))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("macOS Option / Command Protection Active")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("WinLock key-lock is permanently forced off (`0x00`) in HID commands and `PROFILE.DAT`.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Flash Maintenance")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("Formats and rewrites all 3 onboard hardware slots cleanly.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("Rebuild All 3 Slots") {
                        ui.showRebuildConfirmation = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!service.isConnected || service.isBusy)
                }
            }

            sectionCard {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Diagnostic Logs")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("~/Library/Logs/Aperol/aperol.log")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    Spacer()
                    Button("Open Log") {
                        service.openLogFile()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Copy Logs") {
                        service.copyRecentLogsToClipboard()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Clear") {
                        service.clearLogFile()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Footer Bar

    private var footerActionBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                if service.isBusy {
                    ProgressView(value: service.operationProgress)
                        .progressViewStyle(.linear)
                        .frame(maxWidth: 220)
                }
                HStack(spacing: 6) {
                    Button {
                        service.openLogFile()
                    } label: {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .help("Open Diagnostic Log (~/Library/Logs/Aperol/aperol.log)")

                    Text(service.statusMessage ?? (service.isConnected ? "Ready" : "Waiting for Corsair K70 RGB MK.2..."))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.68))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(service.statusMessage ?? "")
                }
            }

            Spacer()

            let aperolAccent = Color(red: 242.0 / 255.0, green: 101.0 / 255.0, blue: 34.0 / 255.0)
            let canReturnToHardware = service.isConnected && !service.isBusy && service.isStreaming

            HStack(spacing: 5) {
                Circle()
                    .fill(service.isStreaming ? aperolAccent : Color.green.opacity(0.85))
                    .frame(width: 6, height: 6)
                Text(service.isStreaming ? "LIVE" : "HW")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(service.isStreaming ? aperolAccent : Color.white.opacity(0.75))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(service.isStreaming ? aperolAccent.opacity(0.16) : Color.white.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(service.isStreaming ? aperolAccent.opacity(0.45) : Color.white.opacity(0.10), lineWidth: 1)
            )
            .fixedSize()
            .help(service.isStreaming ? "Keyboard is showing live unsaved USB preview" : "Keyboard is running standalone onboard flash memory")

            Button {
                service.releaseToHardwareMode()
            } label: {
                Text("Hardware Mode")
                    .font(.system(size: 12, weight: canReturnToHardware ? .semibold : .medium))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(
                        canReturnToHardware
                            ? aperolAccent.opacity(ui.isHoveringHardwareMode ? 0.28 : 0.16)
                            : Color.white.opacity(0.04)
                    )
                    .foregroundColor(canReturnToHardware ? .white : .white.opacity(0.38))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(
                                canReturnToHardware
                                    ? aperolAccent.opacity(ui.isHoveringHardwareMode ? 0.85 : 0.55)
                                    : Color.white.opacity(0.08),
                                lineWidth: 1
                            )
                    )
            }
            .buttonStyle(.plain)
            .fixedSize()
            .disabled(!canReturnToHardware)
            .onHover { hovering in
                ui.isHoveringHardwareMode = hovering
            }
            .help("Discard live preview and return keyboard to saved onboard flash memory")

            Button("Save Slot \(service.activeSlot)") {
                service.saveActiveSlotToFlash(thenQuit: false)
            }
            .buttonStyle(.borderedProminent)
            .tint(aperolAccent)
            .controlSize(.regular)
            .fixedSize()
            .disabled(!service.isConnected || service.isBusy)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Color(white: 0.065))
    }

    // MARK: - Helper Subviews & State Sync

    private var connectionSummary: String {
        guard service.isConnected else { return "Disconnected" }
        if let info = service.deviceInfo {
            return "K70 MK.2 · FW \(info.firmwareVersionString) · \(info.pollingRate.displayName)"
        }
        return service.deviceName
    }

    private func syncLocalDraftsFromActiveSlot(onlyIfEmptyOrUntouched: Bool = false) {
        let profile = service.currentSlotProfile
        if !onlyIfEmptyOrUntouched || ui.slotNameDraft.isEmpty {
            ui.slotNameDraft = profile.name
        }
        if !onlyIfEmptyOrUntouched {
            ui.brushRGB = profile.lighting.primaryColor
            ui.hexInput = ui.brushRGB.hexString
        }
    }

    private func sectionCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(14)
        .background(Color.white.opacity(0.035))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func colorBindingRow(
        title: String,
        rgb: RGBColor,
        onChange: @escaping (RGBColor) -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.75))
            ColorPicker("", selection: Binding(
                get: { rgb.swiftUIColor },
                set: { onChange(RGBColor(swiftUIColor: $0)) }
            ), supportsOpacity: false)
            .labelsHidden()
            Text(rgb.hexString)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.white.opacity(0.55))
        }
    }

    private func topButtonRow(
        title: String,
        rgb: RGBColor,
        disabled: Bool,
        onChange: @escaping (RGBColor) -> Void
    ) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(disabled ? 0.42 : 0.85))
            Spacer()
            Text(rgb.hexString)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.white.opacity(disabled ? 0.35 : 0.6))
            ColorPicker("", selection: Binding(
                get: { rgb.swiftUIColor },
                set: { onChange(RGBColor(swiftUIColor: $0)) }
            ), supportsOpacity: false)
            .labelsHidden()
            .disabled(disabled)
        }
    }
}
