## v2.2.5

> [!CAUTION]
> **All game launch options are temporarily disabled for mainland China.**
>
> This applies to the official mainland China client and its channel distributions, including Bilibili. Launch options will return once enough reports have been collected and startup is verified for the affected distributions.

Open the official launcher for your distribution and start the game manually. Set texture quality to High or higher, turn off DLSS and VSync, then return to the optimizer and select **Optimize only**.

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

- Fixed JP, KR and TW reporting a successful launch after skipping optimization when the power plan or Game DVR step failed. The optimizer now waits up to 60 seconds for the game or launcher to appear, then reports a timeout instead of a false success.
- Skipping optimization still leaves process priority, WSL shutdown and compatibility-mode readiness untouched. The Foxo screen translator still starts.
- GitHub Issues now offers channel feedback, bug report, feature request and usage question templates.

## Quick start

Extract the ZIP for your language to a writable folder and open `Optimizer.exe`. To report a problem, expand the menu beside the activity log and export it. Include the server, steps and any error code. Review personal paths before sharing the log.

[User guide · v2.0.0](docs/GUI-v2.0.0.en.md)

[Download the English CN edition from MirrorChyan](https://mirrorchyan.com/zh/projects?rid=azur-promilia-optimizer-en)
