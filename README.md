# Aperol RGB Controller for MacOS 🍹

<p align="center">
  <strong>Native macOS Hardware RGB &amp; Profile Controller for Corsair K70 RGB MK.2</strong><br>
  Full Corsair iCUE 4.33.138 NXP protocol parity · Zero root privileges · Zero background daemons · 0 MB residual RAM.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B%20Apple%20Silicon-black?style=for-the-badge" alt="macOS 14+ Apple Silicon">
  <img src="https://img.shields.io/badge/Keyboard-Corsair%20K70%20RGB%20MK.2-FF5F00?style=for-the-badge" alt="Corsair K70 RGB MK.2">
  <img src="https://img.shields.io/badge/Protocol-iCUE%204.33.138%20NXP-10B981?style=for-the-badge" alt="NXP Protocol Parity">
  <img src="https://img.shields.io/badge/License-GPL--3.0--or--later-blue?style=for-the-badge" alt="License GPL 3.0 or later">
</p>

---

## ⚡ Features (v2.0)

* **3 Onboard Hardware Profile Slots (`M1 / M2 / M3`):** Full read/write support for the K70 RGB MK.2's 3-slot SPI NOR flash filesystem (`PROFILE.DAT`, `PROFILE.I`, `PROFILE.MAP`, `lghtcnt.cnt`, `lght_XX.d`, `lght_XX.k`, `lght_XX.r`).
* **Non-Destructive Single-Slot Flash & Real Status Polling:** Flashes **only** the active modified slot instead of rewriting all 3 slots, querying MCU `getMaxBufferSize` (`0E 17 01`) and polling `getLastOperationStatus` (`0E 17 0D`) for flash erase/commit completion.
* **Read-Back from Keyboard Flash on Connect:** Automatically reads device firmware/layout/polling info (`0E 01`) and decodes existing onboard profiles (`07 17 07` / `FF` buffer read) without overwriting what is currently running on your keyboard.
* **Uniform Default + Interactive Per-Key Lighting:** Uniform single color across all keys (including ISO keys, Media keys, and both top Corsair logo LEDs) by default, plus click-and-drag interactive per-key & quick-zone painting (`WASD`, `Arrows`, `F-Row`, `Modifiers`, `Numpad`, `Media`, `Logos`, `Top 3`).
* **10 Onboard MCU Hardware Effects:** `Static Color`, `Rainbow Wave`, `Spiral Rainbow`, `Color Shift`, `Color Pulse`, `Color Wave`, `Visor`, `Rain`, `Type Lighting (Key)`, `Type Lighting (Ripple)`, and smooth multi-stop `Gradient` — executed autonomously by the keyboard MCU with 0% macOS CPU usage.
* **Customizable Top 3 Buttons (`PROFILE.I`):** Auto-Sync ON by default to match your primary color uniformly, or customize `Profile Switch`, `Brightness`, `WinLock Locked`, and `WinLock Unlocked` LEDs individually (`PROFILE.I[253..264]`).
* **Native Hardware Controls:**
  * 4-step Hardware Brightness (`0%`, `33%`, `66%`, `100%` via `07 05 02 00 <0..3>`)
  * Native USB Polling Rate selector (`125 / 250 / 500 / 1000 Hz` via `07 0A 00 00 <8|4|2|1>`)
  * Profile Switch Indication Flash (`07 13 E0 00 R G B <sec>`)
* **Permanent macOS Option / Command Safety:** Forces WinLock key-lock permanently disabled (`07 48 00 00` and `PROFILE.DAT = 50 00 00 00`) so `Option` and `Command` keys are never locked.
* **0 MB Residual RAM Architecture:** Pure synchronous IOKit HID app; click **Save & Quit** to commit to SPI flash, return the keyboard to standalone hardware mode, and exit completely.

---

## 🔌 Verified NXP USB HID Protocol (`0xFFC2 : 0x0004`)

All protocol commands and key/LED mappings were verified statically against Corsair iCUE 4.33.138 (`libLegacyProtocols.dylib`, `libk70_rgb_mk_2.dylib`, `libUniversalKey.dylib`):

| Function | HID Report (64B Feature) | Notes |
| --- | --- | --- |
| Operating Mode | `07 04 <mode> 00` | `0x01` Hardware, `0x02` Software live preview |
| Hardware Brightness | `07 05 02 00 <level>` | `0x00`=0%, `0x01`=33%, `0x02`=66%, `0x03`=100% |
| WinLock Disabled (macOS) | `07 48 00 00` | Always unlocked (`0x80` = locked) |
| USB Polling Rate | `07 0A 00 00 <code_>` | `1`=1000 Hz, `2`=500 Hz, `4`=250 Hz, `8`=125 Hz |
| Switch Indicator Flash | `07 13 E0 00 R G B sec` | Visual confirmation flash (`1..10s`) |
| Device Info Query | `0E 01 00 00` | BCD FW/BL versions, polling rate, hardware layout |
| Live 16.8M RGB Planar | `7F <1..3> <len> 00 ...` + `07 28 <ch> 03 <fin> 00` | Dirty-checked 168-byte R/G/B planes (`ch=1..3`) |
| Flash Filesystem Ops | `07 17 <op>` / `0E 17 <op>` | Open write/read, flush (`09`), load (`0A`), close (`08`), commit (`0E`), status (`0D`) |

**Verified Top/Special LED Indices (K70 RGB MK.2):**
* `Key_Profile`: Live `125` · Flash: *Protected* (configured in `PROFILE.I[253..255]`)
* `Brightness`: Live `137` · Flash `93` (*Protected*, configured in `PROFILE.I[256..258]`)
* `WinLock`: Live `8` · Flash `96` (*Protected*, configured in `PROFILE.I[259..264]`)
* `Led_KeyboardTopLogo1` / `Logo2`: Live `47` / `59` · Flash `123` / `131`
* `NonUsBackslash` (`< >`): Live `16` · Flash `12`
* `NonUsTilde` (`# ~`): Live `114` · Flash `78`
* Total LEDs: `116` (`113` non-protected flashable in `lght_XX.k` + `3` Protected top buttons).

---

## 🚀 Tests, Build & Installation

```sh
# Clone repository
git clone https://github.com/srhnagn/Aperol-RGB-Controller-for-MacOS.git
cd "Aperol-RGB-Controller-for-MacOS"

chmod +x build.sh

# Run NXP protocol & key-map unit tests + build app bundle
./build.sh --test

# Compile, test/build, sign, and install into /Applications
./build.sh --test --install
```

After building with `--install`, launch **`/Applications/Aperol RGB Controller.app`** via Spotlight or Finder.

---

## 📜 License

Licensed under the [GPL-3.0-or-later](LICENSE) terms.
Copyright (C) 2026 Aperol.
