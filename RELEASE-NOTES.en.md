> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What's new

- The desktop window brings launch, cache management, restore and monitoring together. Choose the Windows, light or dark theme. Click the status line to read or copy the script output.
- The optimizer scans for clients on startup. If it finds multiple installations, select the one to launch. You can also choose the folder containing the game executable and its matching `_Data` folder.
- Switch between CN only and All servers in the client selector. In All servers, select JP to use the optional Foxo launch action. Foxo requires a separate installation.
- Updates are checked against the latest stable release. Some diagnostic messages use the underlying script’s language.

## Quick start

Download the ZIP or 7z for your language, extract the whole archive to a writable folder and open `Optimizer.exe`. Windows 10 or 11 with Windows PowerShell 5.1 is required. The BAT launchers are also included.
