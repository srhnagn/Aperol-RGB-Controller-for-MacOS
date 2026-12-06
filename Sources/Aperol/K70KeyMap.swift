// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Aperol

import CoreGraphics
import Foundation

/// Logical keyboard zones for quick selection and per-key painting.
public enum K70Zone: String, CaseIterable, Sendable {
    case all = "All Keys"
    case wasd = "WASD"
    case arrows = "Arrows"
    case functionRow = "F-Row"
    case modifiers = "Modifiers"
    case numpad = "Numpad"
    case media = "Media"
    case logos = "Logos"
    case topButtons = "Top 3"
    case mainAlpha = "Main Keys"
}

/// Hardware LED definition for the Corsair K70 RGB MK.2 verified against iCUE 4.33.138.
public struct K70Led: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let universalKeyId: UInt16
    public let liveIndex: Int
    public let hwpIndex: UInt8?
    public let isProtected: Bool
    public let isIsoOnly: Bool
    public let zone: K70Zone
    public let rect: CGRect

    public init(
        id: String,
        label: String,
        universalKeyId: UInt16,
        liveIndex: Int,
        hwpIndex: UInt8?,
        isProtected: Bool,
        isIsoOnly: Bool,
        zone: K70Zone,
        rect: CGRect
    ) {
        self.id = id
        self.label = label
        self.universalKeyId = universalKeyId
        self.liveIndex = liveIndex
        self.hwpIndex = hwpIndex
        self.isProtected = isProtected
        self.isIsoOnly = isIsoOnly
        self.zone = zone
        self.rect = rect
    }
}

/// Complete K70 RGB MK.2 key/LED catalog sorted in ascending UniversalKey::Id order
/// matching iCUE's `NxpHwpLightingsSerializer::makeKFile`.
public enum K70KeyMap {
    public static let allLeds: [K70Led] = [
        K70Led(id: "Escape", label: "Esc", universalKeyId: 1, liveIndex: 0, hwpIndex: 0, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 398.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "F1", label: "F1", universalKeyId: 2, liveIndex: 12, hwpIndex: 8, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 561.0, y: 291.0, width: 63.0, height: 69.0)),
        K70Led(id: "F2", label: "F2", universalKeyId: 3, liveIndex: 24, hwpIndex: 16, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 658.0, y: 291.0, width: 63.0, height: 69.0)),
        K70Led(id: "F3", label: "F3", universalKeyId: 4, liveIndex: 36, hwpIndex: 24, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 755.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "F4", label: "F4", universalKeyId: 5, liveIndex: 48, hwpIndex: 32, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 852.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "F5", label: "F5", universalKeyId: 6, liveIndex: 60, hwpIndex: 40, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 1016.0, y: 291.0, width: 63.0, height: 69.0)),
        K70Led(id: "F6", label: "F6", universalKeyId: 7, liveIndex: 72, hwpIndex: 48, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 1112.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "F7", label: "F7", universalKeyId: 8, liveIndex: 84, hwpIndex: 56, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 1210.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "F8", label: "F8", universalKeyId: 9, liveIndex: 96, hwpIndex: 64, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 1307.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "F9", label: "F9", universalKeyId: 10, liveIndex: 108, hwpIndex: 72, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 1470.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "F10", label: "F10", universalKeyId: 11, liveIndex: 120, hwpIndex: 80, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 1567.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "F11", label: "F11", universalKeyId: 12, liveIndex: 132, hwpIndex: 88, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 1664.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "GraveAccentAndTilde", label: "` ~", universalKeyId: 13, liveIndex: 1, hwpIndex: 1, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 398.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "1", label: "1", universalKeyId: 14, liveIndex: 13, hwpIndex: 9, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 495.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "2", label: "2", universalKeyId: 15, liveIndex: 25, hwpIndex: 17, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 593.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "3", label: "3", universalKeyId: 16, liveIndex: 37, hwpIndex: 25, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 690.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "4", label: "4", universalKeyId: 17, liveIndex: 49, hwpIndex: 33, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 787.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "5", label: "5", universalKeyId: 18, liveIndex: 61, hwpIndex: 41, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 885.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "6", label: "6", universalKeyId: 19, liveIndex: 73, hwpIndex: 49, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 982.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "7", label: "7", universalKeyId: 20, liveIndex: 85, hwpIndex: 57, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1079.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "8", label: "8", universalKeyId: 21, liveIndex: 97, hwpIndex: 65, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1177.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "9", label: "9", universalKeyId: 22, liveIndex: 109, hwpIndex: 73, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1274.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "0", label: "0", universalKeyId: 23, liveIndex: 121, hwpIndex: 81, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1372.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "MinusAndUnderscore", label: "- _", universalKeyId: 24, liveIndex: 133, hwpIndex: 89, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1469.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "Tab", label: "Tab", universalKeyId: 25, liveIndex: 2, hwpIndex: 2, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 399.0, y: 494.0, width: 112.0, height: 71.0)),
        K70Led(id: "Q", label: "Q", universalKeyId: 26, liveIndex: 14, hwpIndex: 10, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 545.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "W", label: "W", universalKeyId: 27, liveIndex: 26, hwpIndex: 18, isProtected: false, isIsoOnly: false, zone: .wasd, rect: CGRect(x: 643.0, y: 494.0, width: 63.0, height: 71.0)),
        K70Led(id: "E", label: "E", universalKeyId: 28, liveIndex: 38, hwpIndex: 26, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 739.0, y: 494.0, width: 65.0, height: 71.0)),
        K70Led(id: "R", label: "R", universalKeyId: 29, liveIndex: 50, hwpIndex: 34, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 837.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "T", label: "T", universalKeyId: 30, liveIndex: 62, hwpIndex: 42, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 934.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "Y", label: "Y", universalKeyId: 31, liveIndex: 74, hwpIndex: 50, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1031.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "U", label: "U", universalKeyId: 32, liveIndex: 86, hwpIndex: 58, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1128.0, y: 494.0, width: 65.0, height: 71.0)),
        K70Led(id: "I", label: "I", universalKeyId: 33, liveIndex: 98, hwpIndex: 66, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1226.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "O", label: "O", universalKeyId: 34, liveIndex: 110, hwpIndex: 74, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1324.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "P", label: "P", universalKeyId: 35, liveIndex: 122, hwpIndex: 82, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1420.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "BracketLeft", label: "[ {", universalKeyId: 36, liveIndex: 134, hwpIndex: 90, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1517.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "CapsLock", label: "Caps", universalKeyId: 37, liveIndex: 3, hwpIndex: 3, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 399.0, y: 591.0, width: 138.0, height: 70.0)),
        K70Led(id: "A", label: "A", universalKeyId: 38, liveIndex: 15, hwpIndex: 11, isProtected: false, isIsoOnly: false, zone: .wasd, rect: CGRect(x: 570.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "S", label: "S", universalKeyId: 39, liveIndex: 27, hwpIndex: 19, isProtected: false, isIsoOnly: false, zone: .wasd, rect: CGRect(x: 667.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "D", label: "D", universalKeyId: 40, liveIndex: 39, hwpIndex: 27, isProtected: false, isIsoOnly: false, zone: .wasd, rect: CGRect(x: 764.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "F", label: "F", universalKeyId: 41, liveIndex: 51, hwpIndex: 35, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 862.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "G", label: "G", universalKeyId: 42, liveIndex: 63, hwpIndex: 43, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 958.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "H", label: "H", universalKeyId: 43, liveIndex: 75, hwpIndex: 51, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1056.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "J", label: "J", universalKeyId: 44, liveIndex: 87, hwpIndex: 59, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1153.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "K", label: "K", universalKeyId: 45, liveIndex: 99, hwpIndex: 67, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1250.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "L", label: "L", universalKeyId: 46, liveIndex: 111, hwpIndex: 75, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1347.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "SemicolonAndColon", label: "; :", universalKeyId: 47, liveIndex: 123, hwpIndex: 83, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1445.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "ApostropheAndDoubleQuote", label: "' \"", universalKeyId: 48, liveIndex: 135, hwpIndex: 91, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1542.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "LeftShift", label: "⇧", universalKeyId: 49, liveIndex: 4, hwpIndex: 4, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 400.0, y: 688.0, width: 185.0, height: 70.0)),
        K70Led(id: "NonUsBackslash", label: "< >", universalKeyId: 50, liveIndex: 16, hwpIndex: 12, isProtected: false, isIsoOnly: true, zone: .mainAlpha, rect: CGRect(x: 520.0, y: 688.0, width: 65.0, height: 70.0)),
        K70Led(id: "Z", label: "Z", universalKeyId: 51, liveIndex: 28, hwpIndex: 20, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 619.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "X", label: "X", universalKeyId: 52, liveIndex: 40, hwpIndex: 28, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 716.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "C", label: "C", universalKeyId: 53, liveIndex: 52, hwpIndex: 36, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 813.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "V", label: "V", universalKeyId: 54, liveIndex: 64, hwpIndex: 44, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 910.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "B", label: "B", universalKeyId: 55, liveIndex: 76, hwpIndex: 52, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1007.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "N", label: "N", universalKeyId: 56, liveIndex: 88, hwpIndex: 60, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1104.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "M", label: "M", universalKeyId: 57, liveIndex: 100, hwpIndex: 68, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1202.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "CommaAndLessThan", label: ", <", universalKeyId: 58, liveIndex: 112, hwpIndex: 76, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1299.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "PeriodAndBiggerThan", label: ". >", universalKeyId: 59, liveIndex: 124, hwpIndex: 84, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1396.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "SlashAndQuestionMark", label: "/ ?", universalKeyId: 60, liveIndex: 136, hwpIndex: 92, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1493.0, y: 688.0, width: 64.0, height: 70.0)),
        K70Led(id: "LeftCtrl", label: "⌃", universalKeyId: 61, liveIndex: 5, hwpIndex: 5, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 400.0, y: 785.0, width: 113.0, height: 70.0)),
        K70Led(id: "LeftGui", label: "⌘", universalKeyId: 62, liveIndex: 17, hwpIndex: 13, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 546.0, y: 785.0, width: 64.0, height: 70.0)),
        K70Led(id: "LeftAlt", label: "⌥", universalKeyId: 63, liveIndex: 29, hwpIndex: 21, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 643.0, y: 785.0, width: 88.0, height: 70.0)),
        K70Led(id: "Space", label: "Space", universalKeyId: 65, liveIndex: 53, hwpIndex: 37, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 766.0, y: 785.0, width: 596.0, height: 70.0)),
        K70Led(id: "RightAlt", label: "⌥", universalKeyId: 68, liveIndex: 89, hwpIndex: 61, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 1396.0, y: 785.0, width: 88.0, height: 70.0)),
        K70Led(id: "RightGui", label: "⌘", universalKeyId: 69, liveIndex: 101, hwpIndex: 69, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 1517.0, y: 785.0, width: 64.0, height: 70.0)),
        K70Led(id: "Application", label: "Fn", universalKeyId: 70, liveIndex: 113, hwpIndex: 77, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 1615.0, y: 785.0, width: 64.0, height: 70.0)),
        K70Led(id: "Brightness", label: "☀", universalKeyId: 72, liveIndex: 137, hwpIndex: 93, isProtected: true, isIsoOnly: false, zone: .topButtons, rect: CGRect(x: 806.0, y: 165.0, width: 62.0, height: 50.0)),
        K70Led(id: "F12", label: "F12", universalKeyId: 73, liveIndex: 6, hwpIndex: 6, isProtected: false, isIsoOnly: false, zone: .functionRow, rect: CGRect(x: 1762.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "PrintScreen", label: "Prt", universalKeyId: 74, liveIndex: 18, hwpIndex: 14, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1885.0, y: 291.0, width: 64.0, height: 69.0)),
        K70Led(id: "ScrollLock", label: "Scr", universalKeyId: 75, liveIndex: 30, hwpIndex: 22, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1983.0, y: 291.0, width: 63.0, height: 69.0)),
        K70Led(id: "PauseBreak", label: "Pau", universalKeyId: 76, liveIndex: 42, hwpIndex: 30, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 2081.0, y: 291.0, width: 63.0, height: 69.0)),
        K70Led(id: "Insert", label: "Ins", universalKeyId: 77, liveIndex: 54, hwpIndex: 38, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1886.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "Home", label: "Hm", universalKeyId: 78, liveIndex: 66, hwpIndex: 46, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1983.0, y: 399.0, width: 63.0, height: 69.0)),
        K70Led(id: "PageUp", label: "PgU", universalKeyId: 79, liveIndex: 78, hwpIndex: 54, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 2081.0, y: 399.0, width: 63.0, height: 69.0)),
        K70Led(id: "BracketRight", label: "] }", universalKeyId: 80, liveIndex: 90, hwpIndex: 62, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1615.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "Backslash", label: "\\ |", universalKeyId: 81, liveIndex: 102, hwpIndex: 70, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1713.0, y: 494.0, width: 112.0, height: 71.0)),
        K70Led(id: "NonUsTilde", label: "# ~", universalKeyId: 82, liveIndex: 114, hwpIndex: 78, isProtected: false, isIsoOnly: true, zone: .mainAlpha, rect: CGRect(x: 1640.0, y: 591.0, width: 64.0, height: 70.0)),
        K70Led(id: "Enter", label: "⏎", universalKeyId: 83, liveIndex: 126, hwpIndex: 86, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 1640.0, y: 591.0, width: 185.0, height: 70.0)),
        K70Led(id: "EqualsAndPlus", label: "= +", universalKeyId: 85, liveIndex: 7, hwpIndex: 7, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1567.0, y: 399.0, width: 64.0, height: 69.0)),
        K70Led(id: "Backspace", label: "⌫", universalKeyId: 87, liveIndex: 31, hwpIndex: 23, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 1664.0, y: 400.0, width: 161.0, height: 69.0)),
        K70Led(id: "Delete", label: "Del", universalKeyId: 88, liveIndex: 43, hwpIndex: 31, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1885.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "End", label: "End", universalKeyId: 89, liveIndex: 55, hwpIndex: 39, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 1982.0, y: 494.0, width: 63.0, height: 71.0)),
        K70Led(id: "PageDown", label: "PgD", universalKeyId: 90, liveIndex: 67, hwpIndex: 47, isProtected: false, isIsoOnly: false, zone: .mainAlpha, rect: CGRect(x: 2079.0, y: 494.0, width: 63.0, height: 71.0)),
        K70Led(id: "RightShift", label: "⇧", universalKeyId: 91, liveIndex: 79, hwpIndex: 55, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 1591.0, y: 688.0, width: 234.0, height: 70.0)),
        K70Led(id: "RightCtrl", label: "⌃", universalKeyId: 92, liveIndex: 91, hwpIndex: 63, isProtected: false, isIsoOnly: false, zone: .modifiers, rect: CGRect(x: 1713.0, y: 785.0, width: 112.0, height: 70.0)),
        K70Led(id: "UpArrow", label: "↑", universalKeyId: 93, liveIndex: 103, hwpIndex: 71, isProtected: false, isIsoOnly: false, zone: .arrows, rect: CGRect(x: 1982.0, y: 688.0, width: 63.0, height: 70.0)),
        K70Led(id: "LeftArrow", label: "←", universalKeyId: 94, liveIndex: 115, hwpIndex: 79, isProtected: false, isIsoOnly: false, zone: .arrows, rect: CGRect(x: 1885.0, y: 785.0, width: 63.0, height: 70.0)),
        K70Led(id: "DownArrow", label: "↓", universalKeyId: 95, liveIndex: 127, hwpIndex: 87, isProtected: false, isIsoOnly: false, zone: .arrows, rect: CGRect(x: 1982.0, y: 785.0, width: 63.0, height: 70.0)),
        K70Led(id: "RightArrow", label: "→", universalKeyId: 96, liveIndex: 139, hwpIndex: 95, isProtected: false, isIsoOnly: false, zone: .arrows, rect: CGRect(x: 2079.0, y: 785.0, width: 63.0, height: 70.0)),
        K70Led(id: "WinLock", label: "LOCK", universalKeyId: 97, liveIndex: 8, hwpIndex: 96, isProtected: true, isIsoOnly: false, zone: .topButtons, rect: CGRect(x: 880.0, y: 165.0, width: 66.0, height: 50.0)),
        K70Led(id: "Mute", label: "🔇", universalKeyId: 98, liveIndex: 20, hwpIndex: 104, isProtected: false, isIsoOnly: false, zone: .media, rect: CGRect(x: 2189.0, y: 165.0, width: 90.0, height: 52.0)),
        K70Led(id: "Stop", label: "■", universalKeyId: 99, liveIndex: 32, hwpIndex: 112, isProtected: false, isIsoOnly: false, zone: .media, rect: CGRect(x: 2193.0, y: 282.0, width: 86.0, height: 44.0)),
        K70Led(id: "ScanPreviousTrack", label: "⏮", universalKeyId: 100, liveIndex: 44, hwpIndex: 120, isProtected: false, isIsoOnly: false, zone: .media, rect: CGRect(x: 2285.0, y: 282.0, width: 91.0, height: 44.0)),
        K70Led(id: "PlayPause", label: "⏯", universalKeyId: 101, liveIndex: 56, hwpIndex: 128, isProtected: false, isIsoOnly: false, zone: .media, rect: CGRect(x: 2382.0, y: 282.0, width: 91.0, height: 44.0)),
        K70Led(id: "ScanNextTrack", label: "⏭", universalKeyId: 102, liveIndex: 68, hwpIndex: 136, isProtected: false, isIsoOnly: false, zone: .media, rect: CGRect(x: 2479.0, y: 282.0, width: 85.0, height: 44.0)),
        K70Led(id: "NumLock", label: "Num", universalKeyId: 103, liveIndex: 80, hwpIndex: 100, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2204.0, y: 398.0, width: 64.0, height: 70.0)),
        K70Led(id: "KeypadSlash", label: "/", universalKeyId: 104, liveIndex: 92, hwpIndex: 108, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2301.0, y: 398.0, width: 64.0, height: 70.0)),
        K70Led(id: "KeypadAsterisk", label: "*", universalKeyId: 105, liveIndex: 104, hwpIndex: 116, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2398.0, y: 398.0, width: 64.0, height: 70.0)),
        K70Led(id: "KeypadMinus", label: "-", universalKeyId: 106, liveIndex: 116, hwpIndex: 124, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2496.0, y: 398.0, width: 63.0, height: 70.0)),
        K70Led(id: "KeypadPlus", label: "+", universalKeyId: 107, liveIndex: 128, hwpIndex: 132, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2495.0, y: 495.0, width: 64.0, height: 167.0)),
        K70Led(id: "KeypadEnter", label: "↵", universalKeyId: 108, liveIndex: 140, hwpIndex: 140, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2495.0, y: 688.0, width: 64.0, height: 165.0)),
        K70Led(id: "Keypad7", label: "7", universalKeyId: 109, liveIndex: 9, hwpIndex: 97, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2203.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "Keypad8", label: "8", universalKeyId: 110, liveIndex: 21, hwpIndex: 105, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2300.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "Keypad9", label: "9", universalKeyId: 111, liveIndex: 33, hwpIndex: 113, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2397.0, y: 494.0, width: 64.0, height: 71.0)),
        K70Led(id: "Keypad4", label: "4", universalKeyId: 113, liveIndex: 57, hwpIndex: 129, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2203.0, y: 591.0, width: 63.0, height: 71.0)),
        K70Led(id: "Keypad5", label: "5", universalKeyId: 114, liveIndex: 69, hwpIndex: 137, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2300.0, y: 591.0, width: 64.0, height: 71.0)),
        K70Led(id: "Keypad6", label: "6", universalKeyId: 115, liveIndex: 81, hwpIndex: 101, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2397.0, y: 591.0, width: 64.0, height: 71.0)),
        K70Led(id: "Keypad1", label: "1", universalKeyId: 116, liveIndex: 93, hwpIndex: 109, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2203.0, y: 688.0, width: 63.0, height: 69.0)),
        K70Led(id: "Keypad2", label: "2", universalKeyId: 117, liveIndex: 105, hwpIndex: 117, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2300.0, y: 688.0, width: 63.0, height: 69.0)),
        K70Led(id: "Keypad3", label: "3", universalKeyId: 118, liveIndex: 117, hwpIndex: 125, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2397.0, y: 688.0, width: 63.0, height: 69.0)),
        K70Led(id: "Keypad0", label: "0", universalKeyId: 119, liveIndex: 129, hwpIndex: 133, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2203.0, y: 785.0, width: 159.0, height: 69.0)),
        K70Led(id: "KeypadPeriodAndDelete", label: ".", universalKeyId: 120, liveIndex: 141, hwpIndex: 141, isProtected: false, isIsoOnly: false, zone: .numpad, rect: CGRect(x: 2397.0, y: 785.0, width: 63.0, height: 69.0)),
        K70Led(id: "Led_KeyboardTopLogo1", label: "LOGO L", universalKeyId: 642, liveIndex: 47, hwpIndex: 123, isProtected: false, isIsoOnly: false, zone: .logos, rect: CGRect(x: 1284.0, y: 131.0, width: 195.0, height: 78.0)),
        K70Led(id: "Led_KeyboardTopLogo2", label: "LOGO R", universalKeyId: 643, liveIndex: 59, hwpIndex: 131, isProtected: false, isIsoOnly: false, zone: .logos, rect: CGRect(x: 1479.0, y: 131.0, width: 195.0, height: 78.0)),
        K70Led(id: "Key_Profile", label: "PRO", universalKeyId: 2931, liveIndex: 125, hwpIndex: nil, isProtected: true, isIsoOnly: false, zone: .topButtons, rect: CGRect(x: 728.0, y: 165.0, width: 66.0, height: 50.0))
    ]

    /// All 113 non-protected flashable LEDs with a valid `hwpIndex` for `lght_XX.k`.
    public static let flashableLeds: [K70Led] = allLeds.filter { !$0.isProtected && $0.hwpIndex != nil }

    /// Bounding rectangle enclosing all CAD key polygons on the K70 RGB MK.2 chassis.
    public static let canvasBounds: CGRect = {
        var bounds = CGRect.null
        for led in allLeds {
            bounds = bounds.union(led.rect)
        }
        return bounds
    }()

    public static let byId: [String: K70Led] = Dictionary(uniqueKeysWithValues: allLeds.map { ($0.id, $0) })

    public static let byHwpIndex: [UInt8: K70Led] = {
        var map: [UInt8: K70Led] = [:]
        for led in allLeds {
            if let hwp = led.hwpIndex {
                map[hwp] = led
            }
        }
        return map
    }()

    public static let byLiveIndex: [Int: K70Led] = Dictionary(uniqueKeysWithValues: allLeds.map { ($0.liveIndex, $0) })

    /// Returns the `K70Led.id` identifiers belonging to the given zone.
    public static func ids(in zone: K70Zone) -> [String] {
        if zone == .all {
            return allLeds.map(\.id)
        }
        return allLeds.filter { $0.zone == zone }.map(\.id)
    }
}
