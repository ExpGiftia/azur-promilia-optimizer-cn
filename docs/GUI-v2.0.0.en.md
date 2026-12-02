# User guide · v2.0.0

[简体中文](GUI-v2.0.0.md) · [English](GUI-v2.0.0.en.md)

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](SIGNING.en.md)

## What changed

- The CN English and Simplified Chinese packages now check their own stable update channel in **Settings → Check for updates**. No CDK is required to check. Choose GitHub or download via MirrorChyan with a CDK. The updater verifies the ZIP and signed manifest before installing to a new folder.
- The GUI uses the official launcher by default. JP always keeps its launcher open in compatibility mode. Other supported servers each have their own toggle.
- Turning off compatibility mode shows a warning for players who launch through platforms such as TapTap or WeGame. After 15 seconds, you can confirm direct launch or cancel.
- **Translate screen** opens Foxo v0.2.0 and guides you through installation. The optimizer remembers the folder containing `Foxo.exe`.
- Optimization and restore identify each game by its executable path. The all-server tools recognize `AzurPromiliaTW.exe`.

## Quick start

Extract the ZIP or 7z for your language to a writable folder and open `Optimizer.exe`. To report a problem, expand the menu beside the activity log and export it. Include the server, steps and any error code. Review personal paths before sharing the log.

## Logs and recovery

Use the arrow beside **Activity log** to export the session or open its folder. Logs go in `logs` beside the executable, with a fallback under the current user’s local application data if that folder is unwritable.

When an operation fails, the dialog shows the saved log path. **Open logs folder** opens that location again. Before attaching the file to a GitHub issue, review personal paths and include your server, reproduction steps, and expected and actual results.

Cleanup stages files before deletion. Migration records moved files and junction changes. After a launch or optimization error, the tool tries to restore the previous power plan, Game DVR value, and process priority. The log identifies items that could not be recovered. Completed deletions, power loss, and forced termination are outside this recovery path.
