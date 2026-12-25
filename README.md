![ProConToXbox Banner](Assets/banner.png)


# ProConToXbox

**Use your Nintendo Switch Pro Controller as an Xbox 360 controller on Windows.**

ProConToXbox is a lightweight controller translation tool that converts Nintendo Switch Pro Controller input into XInput, allowing compatibility with games that support Xbox controllers.

---

## Features

- **XInput Support** — Emulates an Xbox 360 controller.
- **Bluetooth Support** — Connects to the Nintendo Switch Pro Controller.
- **HD Rumble** — Supports controller vibration feedback.
- **Custom Configuration** — Adjustable button mappings and stick deadzones.
- **Automatic Reconnection** — Handles controller disconnections and reconnections.
- **Diagnostics & Logging** — Tools for testing input, rumble and troubleshooting.

## Requirements

- Windows
- Nintendo Switch Pro Controller
- Bluetooth or supported USB connection
- ViGEmBus v1.22.0 or later (Auto-installs if not installed already)

## Installation

1. Download the latest release.
2. Extract the archive.
3. Run `install.bat`.
4. Follow the installation prompts.
5. Connect your controller.

Once running, Windows should detect a virtual Xbox 360 controller.

## Configuration

Settings can be adjusted through `Config.xml`.

Available options include button mappings, stick deadzones, rumble and HOME LED behaviour.

## Troubleshooting

**Controller not detected**
- Check your Bluetooth connection.
- Reconnect the controller.
- Verify that Windows detects the HID device.

**No controller input**
- Check the virtual controller using `joy.cpl`.
- Review the diagnostic logs.
- Check for conflicts with Steam Input.

**Rumble not working**
- Verify that rumble is enabled.
- Run `Test-Rumble.bat`.

## Uninstallation

Run `Uninstall.bat` and follow the prompts.

## Credits

- [Nefarius](https://github.com/nefarius)
- [Nintendo Switch Reverse Engineering](https://github.com/dekuNukem/Nintendo_Switch_Reverse_Engineering)
- [BetterJoy](https://github.com/Davidobot/BetterJoy)

## Security
- Marked as safe by VirusTotal with a score of 0/66.#
- Link: b527ea344ee96f4af0f5df8d816d249705b95abd35c922d1234f5637d3d8f4dd (type into VirusTotal search bar or test it yourself)
- Open source, you can inspect the files yourself under 'Source'.
---

**ProConToXbox** · Built for Windows.
