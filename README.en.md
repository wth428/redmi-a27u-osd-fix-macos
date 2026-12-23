# REDMI A27U joystick and OSD recovery for macOS

[简体中文](README.md) · [Download for Mac](https://github.com/wth428/redmi-a27u-osd-fix-macos/releases/latest) · [Case notes](docs/CASE.md) · [Report a result](https://github.com/wth428/redmi-a27u-osd-fix-macos/issues/new/choose)

Does your monitor still show a picture and respond to brightness keys, while pressing its joystick briefly blanks the screen or fails to open the on-screen display (OSD)?

One **REDMI A27U 2025 Type-C** reported an enabled OSD even though the joystick could not open it. A local prototype queried brightness, waited about 50 ms, then requested a single standard factory reset. Brightness and volume changed. The owner confirmed that the joystick opened the physical menu again.

**One confirmed monitor.** The public build follows that command order and was tested with mocks and offline replay. We did not reset the recovered monitor again. The root cause, the need for the initial query, PS5-only operation and long-press power behavior are unconfirmed.

> [!WARNING]
> **A monitor factory reset can erase custom color, calibration, picture and input preferences.** Brightness and sound can change abruptly. Saved readings are partial and cannot undo the reset. Pause audio and note important settings first. **If the menu opens, quit.** Use read-only checks if you cannot accept losing settings.

## Supported setup

| Item | Requirement |
| --- | --- |
| Monitor | REDMI A27U 2025 Type-C, XMI product `0x27A1`, firmware `V1.0.14`, controller `0x5605` |
| Computer | Apple Silicon Mac running macOS 14 or later. The undocumented IOAVService interface may change with OS updates |
| Connection | One external monitor, direct video-capable USB-C cable, Mac desktop visible, DDC/CI working |
| Symptom | The picture works and the physical menu fails while the display reports OSD enabled |

HDMI, docks, Intel Macs, Windows and other display models are outside this release. Do not apply it to an A27Ui, a Xiaomi 34-inch curved display or a 27-inch 2K monitor. **Stop on any mismatch. Do not bypass the checks.**

## Using the app

1. Quit other monitor utilities, pause audio and note important settings. Nudge the joystick to the right. If the menu opens, stop here.
2. Download the application archive ending in `arm64.zip` from [Releases](https://github.com/wth428/redmi-a27u-osd-fix-macos/releases/latest). Unzip and open **A27U OSD Recovery.app**, or [build from source](docs/BUILD.md). Startup is read-only.
3. Wait for the display readings, then select **View readings**. If the check fails, verify the model and cable before choosing **Check again**.
4. Only if the joystick still fails and the setup matches, choose **Factory reset…**. Read the warning, check the box and choose **Save and reset**. Return cancels by default. Keep the monitor powered and connected.
5. Once the picture settles, nudge the joystick right. **The physical menu must open to confirm recovery.** Adjust brightness and volume manually using the saved readings. If the result is unclear or the menu still fails, stop and keep the record.

<img src="docs/images/en.png" alt="Read-only check with brightness, volume, contrast and OSD status" width="564">

*The screenshot uses simulated readings.*

### Download and privacy

This is an ad-hoc signed build without Developer ID signing or Apple notarization. macOS may block it. Verify the release checksum or review and compile the source locally. Keep system protections enabled. [Apple’s guidance](https://support.apple.com/en-us/102445)

The app works offline without background services or Accessibility permission. Display identifiers stay in memory. Before and after readings and timestamps stay in `~/Library/Application Support/studio.skywu.A27U.Menu/`. These files prevent a second reset in the same Mac account. **Do not delete them or change accounts to retry.**

## What the app does

It checks the connection, model, controller, firmware, capabilities and readings again after confirmation. It saves and verifies the local record before any reset. Its sole settings change is a standard DDC/CI `Set VCP 0x04 = 0x0001`. It never sends a power command, switches input, flashes firmware or directly accesses vendor storage. Only read requests may be retried.

[Case notes and primary sources](docs/CASE.md) · [Build, verify and test](docs/BUILD.md) · [MIT license](LICENSE) · [Credits](THIRD_PARTY.md)

Reports of success, failure and profile mismatches are welcome in [Issues](https://github.com/wth428/redmi-a27u-osd-fix-macos/issues/new/choose). Include the model, firmware, cable and actual joystick behavior. Omit serial numbers, raw EDID, full logs and personal screenshots.

Independent community project. No affiliation with Xiaomi or REDMI.
