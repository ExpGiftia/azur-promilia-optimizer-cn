## v2.2.4

> [!CAUTION]
> **All game launch options are temporarily disabled for mainland China.**
>
> This applies to the official mainland China client and its channel distributions, including Bilibili. Launch options will return once enough reports have been collected and startup is verified for the affected distributions.

Open the official launcher for your distribution and start the game manually. Set texture quality to High or higher, turn off DLSS and VSync, then return to the optimizer and select **Optimize only**.

> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

- Selecting a CN client replaces the main launch button with **Optimize only**. Both BAT entry points also block CN launches. JP, KR and TW retain their existing launch options.
- When reporting a problem, include your distribution, launcher version, steps and what happened. You can export a log from the activity log menu. [GitHub Issues](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/issues)

## Quick start

Extract the ZIP for your language to a writable folder and open `Optimizer.exe`. To report a problem, expand the menu beside the activity log and export it. Include the server, steps and any error code. Review personal paths before sharing the log.

[User guide · v2.0.0](docs/GUI-v2.0.0.en.md)

[Download the English CN edition from MirrorChyan](https://mirrorchyan.com/zh/projects?rid=azur-promilia-optimizer-en)
