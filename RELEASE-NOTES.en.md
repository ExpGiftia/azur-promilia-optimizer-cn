> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

- Starts the selected game directly using `-start=azurpromilia_launcher`. Clicking again reuses the running game process.
- For updates or sign-in, turn on **Settings → Compatibility mode (official launcher)**. Option **6** in the BAT mode menu changes the same setting. The JP launcher stays open in compatibility mode.
- **Translate screen** opens Foxo v0.2.0 and guides you through installation. The optimizer remembers the folder containing `Foxo.exe`.
- Optimization and restore identify each game by its executable path. The all-server tools recognize `AzurPromiliaTW.exe`.

## Quick start

Extract the ZIP or 7z for your language to a writable folder and open `Optimizer.exe`. To report a problem, expand the menu beside the activity log and export it. Include the server, steps and any error code. Review personal paths before sharing the log.

[User guide · v2.0.0-beta.1](docs/GUI-v2.0.0-beta.1.en.md)
