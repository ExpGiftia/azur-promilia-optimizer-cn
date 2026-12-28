## v2.3.1 LTSC · CN server · Windows x64

[简体中文](./RELEASE-NOTES.md) · **English** · [User guide](./README.en.md#quick-start)

[English ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-en.zip) · [简体中文 ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-zh-CN.zip) · [SHA-256](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/SHA256SUMS.txt)

> [!IMPORTANT]
> **Extract the entire ZIP before you open `Optimizer.exe`.** Keep `Optimizer.exe`, `SHA256SUMS.txt` and `SHA256SUMS.txt.p7s` in the same folder.
>
> If the startup check fails, download the ZIP again and extract it to a new folder. Keep your previous version until you’ve confirmed that the new one works.

### What’s changed

- **Startup checks** run offline. The optimizer verifies the manifest signature, then checks the SHA-256 hash of `Optimizer.exe`. This check covers the components embedded in the executable.
- **Update checks** verify the original signing certificate, package language, version and file hashes before installation. The updater checks the files again after writing them. If a write or verification fails during installation, it stops and tries to restore the original files.
- **RAM disk tasks** use the built-in `RamTask.exe` to rebuild the disk at sign-in and run scheduled cleanup in the background. You don’t need to download or start it separately.

### Quick start

1. Download the ZIP for your language, extract all files to a new folder you can write to, and double-click `Optimizer.exe`.
2. On first launch, choose **Quick start** on the left and complete the guide. If you close it early, it opens again next time. To replay it later, choose **Options → Getting started**.
3. Select your CN installation under **Game client** and click **Optimize & launch game**. By default, the official launcher opens. Start the game from there.

If the game is already running, click **Performance** to apply the settings without restarting it.

**Direct launch**

Open **Options** and uncheck **Compatibility mode (official launcher)**. Wait 15 seconds, confirm, then click **Optimize & launch game**. Turn compatibility mode back on if you need the launcher to sign in or update the game. Direct launch has been tested only with simulated clients.

**Graphics and advanced settings**

Adjust the graphics settings in the game. Start with Very High, set the frame rate cap to 120 FPS, turn off VSync and DLSS, and select FSR.

Selecting **Advanced** opens a dialog with **Go back** selected by default. Choose **Continue**, then confirm twice, waiting three seconds each time. The guide covers graphics, cache migration, RAM disk setup, performance recording and recovery.

### Using the RAM disk

Close the game and launcher first. **If you created a RAM disk with an earlier version, restore it with that version and set it up again with the new one.** This updates the background component that rebuilds the disk at sign-in.

The optimizer checks cache paths before creating the RAM disk, starting it manually or rebuilding it at sign-in. If it recognizes a junction from a previous migration, it restores the cache path as a regular folder under your `%TEMP%` directory and disables the old repair task. The original files stay on the destination drive. The operation stops if backups conflict or the optimizer cannot identify a link.

### Signing and screen translation

**Windows may report an untrusted publisher by default.** The optimizer uses a self-signed certificate and leaves Windows trust settings unchanged. Before importing the certificate manually, verify its SHA-256 fingerprint. [Verify and trust the self-signed certificate](./docs/SIGNING.en.md)

**Foxo v0.7.2** · Japanese to Simplified Chinese · [Windows x64 portable ZIP](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip) · [Update EXE](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo.exe)
