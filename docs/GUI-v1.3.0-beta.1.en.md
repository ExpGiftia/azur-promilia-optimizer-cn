# User guide · v1.3.0-beta.1

[简体中文](GUI-v1.3.0-beta.1.md) · [English](GUI-v1.3.0-beta.1.en.md)

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](SIGNING.en.md)

## What changed

- The launch button now stands on its own, with quick actions aligned in four columns. Selecting JP locks Keep launcher open so closing the launcher cannot interrupt the game.
- The CN edition scans CN, JP, TW and KR by default. Select CN only in the client menu to narrow the scope. Clearing a cache shared by CN and TW affects both clients.
- The dashboard uses GPU rendering when available. If the graphics device is unavailable or lost, it switches to software rendering. The activity log records the adapter name or the fallback error code.
- The dashboard, menus, dialogs and log use embedded Source Han Sans. Body text uses weight 400, emphasized text 600 and titles 700. The font permits commercial use and requires no installation. [Font license](../LICENSE-Source-Han-Sans.txt)
- Rescanning keeps a valid custom installation selected. If the selected client has disappeared, the dashboard asks you to choose again.
- Use **Translate screen** to open Foxo v0.2.0 independently. This release translates Japanese into Simplified Chinese. [Screen translation with Foxo](../README.en.md)

## Quick start

Extract the ZIP or 7z for your language to a writable folder and open `Optimizer.exe`. To report a problem, expand the menu beside the activity log and export it. Include the server, steps and any error code. Review personal paths before sharing the log.

## Logs and recovery

Use the arrow beside **Activity log** to export the session or open its folder. Logs go in `logs` beside the executable, with a fallback under the current user’s local application data if that folder is unwritable.

When an operation fails, the dialog shows the saved log path. **Open logs folder** opens that location again. Before attaching the file to a GitHub issue, review personal paths and include your server, reproduction steps, and expected and actual results.

Cleanup stages files before deletion. Migration records moved files and junction changes. After a launch or optimization error, the tool tries to restore the previous power plan, Game DVR value, and process priority. The log identifies items that could not be recovered. Completed deletions, power loss, and forced termination are outside this recovery path.
