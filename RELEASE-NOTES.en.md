> **Windows does not trust this publisher by default.** The scripts use a self-signed certificate. Verify the certificate’s SHA-256 fingerprint before deciding whether to trust it. The tool leaves Windows trust settings under your control. [Signature guide](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

- The all-server BAT launcher now offers option **5** to start the JP client with Foxo screen translation. The existing CN entry is available for CN-only play.
- Fixed a timeout when multiple JP installation records are found. The launcher prefers a record with both executables. If only the launcher is available, it waits for `AzurPromiliaJP` in the current session and keeps the JP launcher open.
- Cleanup targets `.spcb` files in the active shader cache. RAM-cache backups and crash logs are preserved. Migration stops on a name collision before moving files from that cache root.
- Foxo and its dependency checks run as a standard user. Cancelling UAC or a failed optimization worker prevents Foxo from starting. Repeated launches check the current session for Foxo running from the selected Python environment.

Extract either archive in full and open the BAT launcher as a standard user. Install Foxo separately and bind the JP game window in Foxo on first use. [Setup and usage](README.en.md)

Tests covered simulated JP startup, launcher retention and Foxo process detection. OCR accuracy, click-through and latency still need live testing in the game.
