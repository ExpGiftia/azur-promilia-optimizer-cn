> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

This build carries forward the previous GUI beta’s features. The executable, diagnostic logs, and download packages now identify the build as `v1.2.1-beta.1`. This release uses the tested dialog, cache, and restore fixes. The newer JP Foxo integration remains on its own branch.

### Features in this build

- Confirmation, update, busy, and error dialogs follow the dashboard theme. Short messages use smaller windows. A log path stays selectable, with a button to open its folder.
- Both the BAT tools and the GUI clean only `.spcb` files in the active shader cache. Migration works on individual game folders and attempts to roll back on failure. Restore stops if another game shares a legacy publisher junction.
- Repair now recreates missing junction targets. The elevation helper can validate a manually selected client, and the restore preview checks all three possible logon repair tasks.
- Defender exclusions are tracked by edition. Existing and untracked entries are preserved. An exclusion shared by both editions is removed when the last edition releases it.

## Quick start

Download the ZIP or 7z for your language, extract the whole archive to a writable folder, and open `Optimizer.exe`. The GUI requires 64-bit Windows.

[User guide · v1.2.1-beta.1](docs/GUI-v1.2.1-beta.1.en.md)
