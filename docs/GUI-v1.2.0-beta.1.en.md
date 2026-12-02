# User guide · v1.2.0-beta.1

[简体中文](GUI-v1.2.0-beta.1.md) · [English](GUI-v1.2.0-beta.1.en.md)

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](SIGNING.en.md)

## Quick start

Download the ZIP or 7z for your language, extract the whole archive to a writable folder, and open `Optimizer.exe`. The GUI requires 64-bit Windows.

## Logs and recovery

Use the arrow beside **Activity log** to export the session or open its folder. Logs go in `logs` beside the executable, with a fallback under the current user’s local application data if that folder is unwritable.

When an operation fails, the dialog shows the saved log path. **Open logs folder** opens that location again. Before attaching the file to a GitHub issue, review personal paths and include your server, reproduction steps, and expected and actual results.

Cleanup stages files before deletion. Migration records moved files and junction changes. After a launch or optimization error, the tool tries to restore the previous power plan, Game DVR value, and process priority. The log identifies items that could not be recovered. Completed deletions, power loss, and forced termination are outside this recovery path.

## Test coverage

Tested on Windows 10 Pro 22H2 (build 19045) using temporary cache files, junctions, scheduled tasks, and stand-in clients. Power and UAC used test providers, and registry writes were isolated. Live game sessions and Defender exclusion changes were outside this run.
