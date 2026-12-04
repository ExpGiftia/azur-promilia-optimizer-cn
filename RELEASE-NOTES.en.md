## v2.2.2

Choose between the official launcher and direct game launch in Options.

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

- Compatibility mode is on by default and opens the official launcher. Turn it off to start the selected game executable directly with `-start=azurpromilia_launcher`.
- Keep launcher open is unavailable during direct launch. Turn compatibility mode back on if you need to update or sign in through the launcher, or if direct launch fails.
- Changing modes while the game is running does not restart it. The change takes effect the next time you start the game.

## Quick start

Extract the ZIP for your language to a writable folder and open `Optimizer.exe`. To report a problem, expand the menu beside the activity log and export it. Include the server, steps and any error code. Review personal paths before sharing the log.

[User guide · v2.0.0](docs/GUI-v2.0.0.en.md)

[Download the English CN edition from MirrorChyan](https://mirrorchyan.com/zh/projects?rid=azur-promilia-optimizer-en)
