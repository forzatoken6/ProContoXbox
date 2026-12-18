# ProConToXbox

A lightweight, zero-GUI background service for Windows that translates a **Nintendo Switch Pro Controller** into a native **Xbox 360 Controller (XInput)**—no desktop apps, system tray icons, or background bloat required.

---

## Features

* **Zero-UI Background Service:** Runs silently via Windows Task Scheduler (`ProConToXboxNative`) and automatically connects or disconnects the virtual Xbox 360 controller whenever you power your Pro Controller on or off.
* **Dual-Mode Packet Support:** Automatically decodes both Nintendo's 60Hz `0x30` Full Reports (12-bit analog sticks) and `0x3F` Simple Bluetooth Reports.
* **Bluetooth-Safe HD Rumble:** Translates Xbox 360 motor feedback (`LargeMotor` and `SmallMotor`) into Nintendo Switch logarithmic HD Rumble (`160 Hz` / `320 Hz`), complete with rate limiting, amplitude caps, and an automatic circuit-breaker fallback to prevent Bluetooth flooding or disconnects.
* **XML Configuration (`Config.xml`):** Customize rumble frequencies, toggle vibration, swap `A/B` or `X/Y` button layouts, adjust analog stick deadzones, and control the blue `HOME` LED ring.
* **Built-In Diagnostic Tools:** Includes standalone double-click testers (`Test-Input.bat` and `Test-Rumble.bat`) and timestamped logs under `Logs\`.

---

## Repository Structure

```text
ProConToXbox/
├── install.bat              # 1-click installer / updater
├── README.md                # Documentation
└── Source/
    ├── ProConXbox.ps1       # Silent background translator & HD Rumble engine
    ├── Config.xml           # User configuration file
    ├── Install.ps1          # Setup, ViGEmBus check, and Scheduled Task registration
    ├── Test-Input.bat       # Double-click live button & analog stick tester
    ├── Test-Rumble.bat      # Double-click 6.5-second HD Rumble pulse tester
    ├── Uninstall.bat        # Clean service and file uninstaller
    └── Logs/                # Runtime and diagnostic logs
```

---

## Installation

1. Download the latest release ZIP from the **Releases** page and extract it to a folder.
2. Double-click **`install.bat`** and click **Yes** on the Administrator prompt.
3. Pair or turn on your Nintendo Switch Pro Controller via Bluetooth—Windows will automatically recognize it as **Controller (XBOX 360 For Windows)**.

*(Note: Requires **ViGEmBus** `v1.22.0` or later. If you are using Steam, disable **Steam Input** for Switch controllers to prevent double-input conflicts.)*

---

## Configuration (`Config.xml`)

You can customize behavior by editing `C:\ProConToXbox\Config.xml` (or `Source\Config.xml` before running `install.bat`), then re-running `install.bat` to apply your changes:

| Key | Default | Description |
| :--- | :--- | :--- |
| `LowFreqRumble` | `160` | Low-frequency rumble pitch in Hz (`40` = subtle, `160` = strong). |
| `HighFreqRumble` | `320` | High-frequency rumble pitch in Hz (`120` = subtle, `320` = strong). |
| `EnableRumble` | `true` | Enables or disables HD Rumble feedback (`true` / `false`). |
| `SwapAB` | `false` | `false` = Xbox physical position (Switch B -> Xbox A); `true` = Nintendo label match. |
| `SwapXY` | `false` | `false` = Xbox physical position (Switch Y -> Xbox X); `true` = Nintendo label match. |
| `deadzone` | `200` | Left analog stick center deadzone (`0`–`2048`). |
| `deadzone2` | `200` | Right analog stick center deadzone (`0`–`2048`). |
| `HomeLEDOn` | `true` | Keeps the blue `HOME` button LED ring lit while connected. |

---

## Troubleshooting & Diagnostics

* **Verify Controller Status:** Press `Win + R`, type `joy.cpl`, and press **Enter** to confirm **Controller (XBOX 360 For Windows)** is active and responding to inputs.
* **Test Raw Inputs:** Double-click `C:\ProConToXbox\Test-Input.bat` to inspect live button and stick readings.
* **Test Vibration:** Double-click `C:\ProConToXbox\Test-Rumble.bat` to run a 3-stage HD Rumble test.
* **Check Logs:** View timestamped events and errors inside `C:\ProConToXbox\Logs\`.

---

## Uninstallation

Double-click **`C:\ProConToXbox\Uninstall.bat`** (or `Source\Uninstall.bat`) and accept the Administrator prompt to stop the background task, remove the startup entry, and delete `C:\ProConToXbox`.

---

## Credits & Third-Party Notices

* Built using **ViGEmBus** and **Nefarius.ViGEm.Client** by [Nefarius Software Solutions e.U.](https://github.com/nefarius/ViGEmBus)
* Switch HD Rumble frequency and amplitude encoding based on reverse-engineered Nintendo Switch HID specifications documented by [dekuNukem/Nintendo_Switch_Reverse_Engineering](https://github.com/dekuNukem/Nintendo_Switch_Reverse_Engineering) and [BetterJoy](https://github.com/Davidobot/BetterJoy).
