// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Aperol

import SwiftUI

@MainActor
private final class CanvasDragState: ObservableObject {
    var lastDraggedLedId: String? = nil
}

/// Interactive visual Corsair K70 RGB MK.2 keyboard map built from verified CAD coordinates.
/// Supports click/drag per-key painting in Static mode and live effect previews for onboard MCU effects.
public struct KeyboardCanvasView: View {
    public let lighting: HardwareLightingConfig
    public let topButtons: TopButtonColors
    public let isISO: Bool
    public let brightness: Double
    public let onPaintLed: (String) -> Void
    public let onPaintZone: (K70Zone) -> Void

    @StateObject private var dragState = CanvasDragState()

    private let quickZones: [K70Zone] = [
        .all, .wasd, .arrows, .functionRow, .modifiers, .numpad, .media, .logos, .topButtons
    ]

    public init(
        lighting: HardwareLightingConfig,
        topButtons: TopButtonColors,
        isISO: Bool,
        brightness: Double = 1.0,
        onPaintLed: @escaping (String) -> Void,
        onPaintZone: @escaping (K70Zone) -> Void
    ) {
        self.lighting = lighting
        self.topButtons = topButtons
        self.isISO = isISO
        self.brightness = brightness
        self.onPaintLed = onPaintLed
        self.onPaintZone = onPaintZone
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            canvasBody
                .aspectRatio(K70KeyMap.canvasBounds.width / K70KeyMap.canvasBounds.height, contentMode: .fit)
                .frame(minHeight: 190, maxHeight: 340)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(quickZones, id: \.self) { zone in
                        Button {
                            onPaintZone(zone)
                        } label: {
                            Text(zone.rawValue)
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.06))
                                .foregroundColor(.white.opacity(0.85))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(Color.white.opacity(0.09), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var canvasBody: some View {
        if lighting.mode == .staticLighting {
            staticCanvas(phase: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
                staticCanvas(phase: context.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func staticCanvas(phase: TimeInterval) -> some View {
        let bounds = K70KeyMap.canvasBounds
        let padding: CGFloat = 12
        let clampedBrightness = max(0.0, min(1.0, brightness))
        let visibleLeds = K70KeyMap.allLeds.filter { isISO || !$0.isIsoOnly }

        return GeometryReader { geo in
            let availW = max(1, geo.size.width - padding * 2)
            let availH = max(1, geo.size.height - padding * 2)
            let scale = min(availW / bounds.width, availH / bounds.height)
            let totalW = bounds.width * scale
            let totalH = bounds.height * scale
            let originX = (geo.size.width - totalW) / 2.0
            let originY = (geo.size.height - totalH) / 2.0

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.10), Color(white: 0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.10), lineWidth: 1)
                    )

                ForEach(visibleLeds) { led in
                    let frame = scaledRect(for: led, bounds: bounds, scale: scale, originX: originX, originY: originY)
                    let ledRGB = displayRGB(for: led, bounds: bounds, phase: phase).scaled(by: clampedBrightness)
                    let swiftColor = ledRGB.swiftUIColor

                    ZStack {
                        RoundedRectangle(cornerRadius: cornerRadius(for: led), style: .continuous)
                            .fill(Color(white: 0.14).opacity(0.85))
                        RoundedRectangle(cornerRadius: cornerRadius(for: led), style: .continuous)
                            .fill(swiftColor.opacity(0.26))
                        RoundedRectangle(cornerRadius: cornerRadius(for: led), style: .continuous)
                            .stroke(Color.white.opacity(0.10), lineWidth: 0.8)
                        RoundedRectangle(cornerRadius: cornerRadius(for: led), style: .continuous)
                            .stroke(swiftColor.opacity(0.95), lineWidth: led.isProtected ? 1.5 : 1.1)

                        Text(led.label)
                            .font(.system(size: fontSize(for: led, height: frame.height), weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.90))
                            .lineLimit(1)
                            .minimumScaleFactor(0.45)
                            .padding(.horizontal, 1)
                    }
                    .frame(width: max(4, frame.width), height: max(4, frame.height))
                    .position(x: frame.midX, y: frame.midY)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        guard lighting.mode == .staticLighting else { return }
                        if let hit = visibleLeds.first(where: {
                            scaledRect(for: $0, bounds: bounds, scale: scale, originX: originX, originY: originY)
                                .insetBy(dx: -1.5, dy: -1.5)
                                .contains(value.location)
                        }) {
                            if hit.id != dragState.lastDraggedLedId {
                                dragState.lastDraggedLedId = hit.id
                                onPaintLed(hit.id)
                            }
                        }
                    }
                    .onEnded { _ in
                        dragState.lastDraggedLedId = nil
                    }
            )
        }
    }

    private func scaledRect(
        for led: K70Led,
        bounds: CGRect,
        scale: CGFloat,
        originX: CGFloat,
        originY: CGFloat
    ) -> CGRect {
        CGRect(
            x: originX + (led.rect.minX - bounds.minX) * scale,
            y: originY + (led.rect.minY - bounds.minY) * scale,
            width: led.rect.width * scale,
            height: led.rect.height * scale
        )
    }

    private func cornerRadius(for led: K70Led) -> CGFloat {
        if led.zone == .topButtons || led.zone == .media {
            return 5
        }
        return 3.5
    }

    private func fontSize(for led: K70Led, height: CGFloat) -> CGFloat {
        if led.zone == .logos { return max(6, height * 0.34) }
        if led.label.count > 2 { return max(6, height * 0.36) }
        return max(7, height * 0.44)
    }

    private func displayRGB(for led: K70Led, bounds: CGRect, phase: TimeInterval) -> RGBColor {
        let top = topButtons.resolved(primary: lighting.primaryColor)
        if led.id == "Key_Profile" { return top.profile }
        if led.id == "Brightness" { return top.brightness }
        if led.id == "WinLock" { return top.winLockUnlocked }

        if lighting.mode == .staticLighting {
            return lighting.color(forLedId: led.id)
        }

        let speedMult: Double = {
            switch lighting.speed {
            case .slow: return 0.65
            case .medium: return 1.25
            case .fast: return 2.1
            }
        }()

        let normX = Double((led.rect.midX - bounds.minX) / max(1, bounds.width))
        let normY = Double((led.rect.midY - bounds.minY) / max(1, bounds.height))
        let t = phase * speedMult

        switch lighting.mode {
        case .rainbowWave:
            let pos: Double = {
                switch lighting.direction {
                case .left: return normX + t * 0.45
                case .right: return -normX + t * 0.45
                case .up: return normY + t * 0.45
                case .down: return -normY + t * 0.45
                default: return -normX + t * 0.45
                }
            }()
            return hsbColor(hue: pos.truncatingRemainder(dividingBy: 1.0))

        case .spiralRainbow:
            let dx = normX - 0.5
            let dy = normY - 0.5
            let angle = atan2(dy, dx) / (2.0 * .pi)
            // Screen Y increases downward, so atan2(dy, dx) increases clockwise;
            // subtracting phase advances constant hue clockwise, adding advances counter-clockwise.
            let dirSign = (lighting.direction == .counterClockwise) ? 1.0 : -1.0
            let hue = angle + dirSign * t * 0.4
            return hsbColor(hue: hue)

        case .colorWave:
            let pos: Double = {
                switch lighting.direction {
                case .left: return normX + t * 0.5
                case .right: return -normX + t * 0.5
                case .up: return normY + t * 0.5
                case .down: return -normY + t * 0.5
                default: return -normX + t * 0.5
                }
            }()
            let mix = 0.5 + 0.5 * sin(pos * 2.0 * .pi)
            if lighting.useRandomColors {
                return hsbColor(hue: pos)
            }
            return lerp(lighting.primaryColor, lighting.secondaryColor, t: mix)

        case .colorShift, .colorPulse:
            let mix = 0.5 + 0.5 * sin(t * 2.2)
            if lighting.useRandomColors {
                return hsbColor(hue: t * 0.25)
            }
            if lighting.mode == .colorPulse {
                return lighting.primaryColor.scaled(by: 0.2 + 0.8 * mix)
            }
            return lerp(lighting.primaryColor, lighting.secondaryColor, t: mix)

        case .visor:
            let beam = 0.5 + 0.45 * sin(t * 2.0)
            let dist = abs(normX - beam)
            let intensity = max(0.08, 1.0 - dist * 5.0)
            let col = lighting.useRandomColors ? hsbColor(hue: t * 0.2) : lighting.primaryColor
            return col.scaled(by: intensity)

        case .rain:
            let drop = (sin(Double(led.universalKeyId) * 1.7 + t * 3.0) + 1.0) * 0.5
            let col = lighting.useRandomColors ? hsbColor(hue: Double(led.universalKeyId) * 0.09 + t * 0.1) : lighting.primaryColor
            return col.scaled(by: drop > 0.7 ? 1.0 : 0.12)

        case .typeLightingKey, .typeLightingRipple:
            let wave = 0.5 + 0.5 * sin(normX * 4.0 - t * 2.5)
            let base = lighting.useRandomColors ? hsbColor(hue: t * 0.3) : lighting.primaryColor
            return base.scaled(by: 0.25 + 0.75 * wave)

        case .gradient:
            let period = max(1.0, lighting.gradientDurationSeconds)
            let mix = 0.5 + 0.5 * sin((phase / period) * 2.0 * .pi)
            return lerp(lighting.primaryColor, lighting.secondaryColor, t: mix)

        case .staticLighting:
            return lighting.color(forLedId: led.id)
        }
    }

    private func lerp(_ a: RGBColor, _ b: RGBColor, t: Double) -> RGBColor {
        let clamped = max(0.0, min(1.0, t))
        return RGBColor(
            r: UInt8(clamping: Int((Double(a.r) + (Double(b.r) - Double(a.r)) * clamped).rounded())),
            g: UInt8(clamping: Int((Double(a.g) + (Double(b.g) - Double(a.g)) * clamped).rounded())),
            b: UInt8(clamping: Int((Double(a.b) + (Double(b.b) - Double(a.b)) * clamped).rounded()))
        )
    }

    private func hsbColor(hue: Double) -> RGBColor {
        let wrapped = hue - floor(hue)
        let ns = NSColor(hue: wrapped, saturation: 1.0, brightness: 1.0, alpha: 1.0)
            .usingColorSpace(.sRGB) ?? NSColor.red
        return RGBColor(
            r: UInt8(clamping: Int((ns.redComponent * 255.0).rounded())),
            g: UInt8(clamping: Int((ns.greenComponent * 255.0).rounded())),
            b: UInt8(clamping: Int((ns.blueComponent * 255.0).rounded()))
        )
    }
}
