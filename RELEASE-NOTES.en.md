## v2.1.0

If the power plan or Game DVR cannot be changed, you can still launch the game. System setup requests elevation once. External helpers have bounded wait times.

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

- The CN English and Simplified Chinese packages now check their own stable update channel in **Settings → Check for updates**. No CDK is required to check. Choose GitHub or download via MirrorChyan with a CDK. The updater verifies the ZIP and signed manifest before installing to a new folder.
- The GUI uses the official launcher by default. JP always keeps its launcher open in compatibility mode. Other supported servers each have their own toggle.
- Turning off compatibility mode shows a warning for players who launch through platforms such as TapTap or WeGame. After 15 seconds, you can confirm direct launch or cancel.
- **Translate screen** opens Foxo v0.2.0 and guides you through installation. The optimizer remembers the folder containing `Foxo.exe`.
- Optimization and restore identify each game by its executable path. The all-server tools recognize `AzurPromiliaTW.exe`.

## Quick start

Extract the ZIP for your language to a writable folder and open `Optimizer.exe`. To report a problem, expand the menu beside the activity log and export it. Include the server, steps and any error code. Review personal paths before sharing the log.

[User guide · v2.0.0](docs/GUI-v2.0.0.en.md)
