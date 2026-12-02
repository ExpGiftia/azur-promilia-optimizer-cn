# User guide · v1.2.1-beta.1

[简体中文](GUI-v1.2.1-beta.1.md) · [English](GUI-v1.2.1-beta.1.en.md)

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](SIGNING.en.md)

## Features in this build

- Confirmation, update, busy, and error dialogs follow the dashboard theme. Short messages use smaller windows. A log path stays selectable, with a button to open its folder.
- Both the BAT tools and the GUI clean only `.spcb` files in the active shader cache. Migration works on individual game folders and attempts to roll back on failure. Restore stops if another game shares a legacy publisher junction.
- Repair now recreates missing junction targets. The elevation helper can validate a manually selected client, and the restore preview checks all three possible logon repair tasks.
- Defender exclusions are tracked by edition. Existing and untracked entries are preserved. An exclusion shared by both editions is removed when the last edition releases it.

## Quick start

Download the ZIP or 7z for your language, extract the whole archive to a writable folder, and open `Optimizer.exe`. The GUI requires 64-bit Windows.

Preview the affected paths before making a change. Confirmation dialogs focus Cancel by default. Folder selection and UAC use the standard Windows dialogs.

## Logs and recovery

Use the arrow beside **Activity log** to export the session or open its folder. Logs go in `logs` beside the executable, with a fallback under the current user’s local application data if that folder is unwritable.

When an operation fails, the dialog shows the saved log path. **Open logs folder** opens that location again. Before attaching the file to a GitHub issue, review personal paths and include your server, reproduction steps, and expected and actual results.

Cleanup stages files before deletion. Migration records moved files and junction changes. After a launch or optimization error, the tool tries to restore the previous power plan, Game DVR value, and process priority. The log identifies items that could not be recovered. Completed deletions, power loss, and forced termination are outside this recovery path.

## Test coverage

Tested on Windows 10 Pro 22H2 (build 19045) using temporary cache files, junctions, scheduled tasks, and stand-in clients. Power and UAC used test providers, and registry writes were isolated. Live game sessions and Defender exclusion changes were outside this run.
