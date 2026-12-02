> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

- The dashboard now runs in native C. The home screen shows the selected client, shader cache size, free space on the system drive, and game status.
- Error dialogs follow the main window’s theme. Choose **Open logs folder** to reopen File Explorer, or select and copy the full log path.
- Cleanup, migration, and combined launch operations now try to undo changes if a later step fails. You can cancel while waiting for the game to start.

## Quick start

Download the ZIP or 7z for your language, extract the whole archive to a writable folder, and open `Optimizer.exe`. The GUI requires 64-bit Windows.

[User guide · v1.2.0-beta.1](docs/GUI-v1.2.0-beta.1.en.md)
