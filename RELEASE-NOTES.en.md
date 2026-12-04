## v2.2.3

This release fixes CN launcher detection and unreadable Chinese update notes. MirrorChyan can now update the current installation and keep your saved CDK.

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

- The optimizer now scans the Bilibili installation folder. When the game and launcher are in separate folders, it can locate the newest numbered launcher belonging to that installation.
- Chinese update notes now display correctly on Windows 10. Long notes scroll while the action buttons stay visible.
- MirrorChyan updates extract and verify the signed package in the installation folder, then replace only changed release files. The optimizer reports conflicting local edits and attempts recovery at the next start if installation was interrupted.
- Your CDK stays encrypted for your Windows account. Saving a blank field or cancelling an edit keeps the existing key. Choose **Clear saved CDK** to remove it.

## Quick start

Extract the ZIP for your language to a writable folder and open `Optimizer.exe`. To report a problem, expand the menu beside the activity log and export it. Include the server, steps and any error code. Review personal paths before sharing the log.

[User guide · v2.0.0](docs/GUI-v2.0.0.en.md)

[Download the English CN edition from MirrorChyan](https://mirrorchyan.com/zh/projects?rid=azur-promilia-optimizer-en)
