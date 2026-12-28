> [!IMPORTANT]
> **v2.3.1 LTSC · Official launcher or direct launch**
>
> **Optimize & launch game** opens the official launcher by default. Turn off compatibility mode to start the game directly. The built-in `RamTask.exe` runs scheduled RAM disk tasks in the background. You don’t need to download or start it separately.
>
> Keep `Optimizer.exe`, `SHA256SUMS.txt` and `SHA256SUMS.txt.p7s` together. Startup verifies the signed manifest and executable offline. If verification fails, extract a fresh official ZIP into a new folder. Keep your previous version for recovery.

<div align="center">

<img src="docs/assets/project-logo.png" width="144" height="144" alt="Azur Promilia Optimizer" />

# Azur Promilia CN-Server Optimizer (PC)

Apply performance settings to the Chinese PC client on Windows. Manage the shader cache and record CPU, memory, and GPU usage to investigate stuttering on Windows.

<a href="https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/latest">Download</a> · <a href="#quick-start">Quick start</a>

<a href="./README.md" lang="zh-CN">简体中文</a> · <strong>English</strong>

<a href="./LICENSE-PolyForm-Noncommercial-1.0.0.md">Code · PolyForm Noncommercial 1.0.0</a> &nbsp;|&nbsp; <a href="./LICENSE">Documentation · CC BY-SA 4.0</a>

</div>

### [Windows x64 v2.3.1 LTSC · Stable release](./RELEASE-NOTES.en.md) · [GitHub](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.3.1) · [SHA-256](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/SHA256SUMS.txt)

[en ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-en.zip) · [zh-CN ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-zh-CN.zip)

Foxo only v0.7.2 · [Portable ZIP](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip) · [Update EXE](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo.exe)

### Quick start

1. Download the [English ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-en.zip), extract all files to a new folder you can write to, and double-click `Optimizer.exe`.
2. On first launch, select **Quick start** on the left and complete the guide. If you close it early, it opens again next time. To replay it later, choose **Options → Getting started**.
3. Select your CN installation under **Game client**, click **Optimize & launch game**, then start the game from the official launcher.

**Direct launch**

Before launching, open **Options** and uncheck **Compatibility mode (official launcher)**. Wait 15 seconds, confirm, then click **Optimize & launch game**. Turn compatibility mode back on if you need the launcher to sign in or update the game. Direct launch has been tested only with simulated clients.

If the game is already running, click **Performance** to apply the settings without restarting it.

**Graphics and advanced settings**

Adjust the graphics settings in the game. Start with Very High, set the frame rate cap to 120 FPS, turn off VSync and DLSS, and select FSR.

Selecting **Advanced** opens a dialog with **Go back** selected by default. Choose **Continue**, then confirm twice, waiting three seconds each time. The guide covers graphics, cache migration, RAM disk, recording and recovery steps.

Set textures to Very High and models to High or higher. Turn off volumetric fog. Try 60 FPS for stability on slower PCs. If you uncap the game, consider matching the driver frame cap to your refresh rate. FSR can reconstruct 1920 × 1080 from 1280 × 720. The internal resolution varies by preset. Adjust other effects to taste.

**RAM disk**

Close the game and launcher before changing RAM disk settings. The optimizer checks for migrated cache folders before it creates, starts or rebuilds the RAM disk at sign-in. Recognized paths return to normal directories under the current user’s `%TEMP%` folder. The old migration repair task is disabled and files on the original drive stay intact. Conflicting backups or unknown links stop the operation. If you installed a RAM disk with an earlier version, restore it with that version and set it up again to update the background component that rebuilds the disk at sign-in.

### [Windows x64 v2.2.7](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.7) · [SHA-256](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/SHA256SUMS.txt)

| GUI language | Optimizer only | Full ZIP · Optimizer + Foxo v0.6.2 |
| --- | --- | --- |
| 简体中文 | [GUI · zh-CN](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Windows-x64-v2.2.7-zh-CN.zip) | [Full · zh-CN](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Optimizer-Foxo-Full-v2.2.7-zh-CN.zip) |
| English | [GUI · en](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Windows-x64-v2.2.7-en.zip) | [Full · en](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Optimizer-Foxo-Full-v2.2.7-en.zip) |

Extract one ZIP to a new folder and run `Optimizer.exe`. The full ZIP includes Foxo v0.6.2 for Japanese to Simplified Chinese translation. Choose **Translate screen** or run `Foxo/Foxo.exe`. Neither ZIP includes BAT scripts.

Foxo only v0.6.2 · [Portable ZIP](https://github.com/ExpGiftia/Foxo/releases/download/v0.6.2/Foxo-OCR-JP-win-x64-v0.6.2.zip) · [Update EXE](https://github.com/ExpGiftia/Foxo/releases/download/v0.6.2/Foxo.exe)

[v2.2.7](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.7) · Older release with manual CN startup.

**Project overview videos (YouTube)** · [中文](https://youtube.com/watch?v=0kyk1XeCL9o&feature=youtu.be) · [English](https://www.youtube.com/watch?v=WTBhEeQLDuM) · [日本語](https://www.youtube.com/watch?v=DDmrg0ne4tQ)

> **Windows may still report an untrusted publisher by default.** This is a trust limitation of self-signed certificates. The tool does not change Windows certificate trust settings.
>
> To trust the signature for your Windows user account, verify the certificate’s SHA-256 hash before importing it manually. [Verify and trust the self-signed certificate](docs/SIGNING.en.md)

The GUI on this branch is written in C and runs as a standalone Windows application. Build it with Visual Studio 2022 Desktop development with C++ and the Windows SDK, then run `Optimizer.exe`. The client card selects the installation. Options contains the language and recording duration. Cache cleanup targets active `.spcb` shader files and keeps RAM-cache backups.

    .\gui\Build.ps1 -Language en

The dashboard, menus, dialogs and log use embedded Source Han Sans. Body text uses weight 400, emphasized text 600 and titles 700. The font permits commercial use and requires no installation. [Font license](LICENSE-Source-Han-Sans.txt)

This branch uses the GPU to draw the dashboard. If hardware rendering is unavailable or the graphics device is lost, the GUI switches to software rendering and keeps your current task open. The activity log shows the graphics adapter or the fallback error code.

Click the arrow in the upper-right corner of **Activity log** and choose **Export log**. File Explorer opens the folder containing the file. A failed operation also saves a log. When reporting it on GitHub, include your server, the steps you took, and the expected and actual results. Check the log for personal paths before attaching it.

The GUI supports both launch modes for CN, JP, KR and TW. In compatibility mode, JP always keeps the launcher open.

**[Archived CN GUI v2.0.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.0.0)** · [Archived user guide](docs/GUI-v2.0.0.en.md)

In builds with MirrorChyan support, open **Options → Software updates → Check for updates**. The optimizer checks the release channel and language of the installed package. Version checks are free. For mirror downloads, enter your personal CDK under **MirrorChyan CDK** in the same menu. Windows encrypts the CDK for your account and retains it across updates. Saving a blank field keeps the existing key. Use **Clear saved CDK** to remove it. GitHub Releases is also available. The updater stages the ZIP inside the installation folder, verifies its hash and signed manifest, and replaces changed release files. Restart to use the new version. Conflicting local edits are preserved and reported.

[Stable scripts v1.1.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.1.0)

<details>
<summary>All versions, newest version number first</summary>

| Version | Distribution |
| --- | --- |
| [v2.2.7](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.7) | Stable GUI release |
| [v2.2.6](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.6) | Stable GUI release |
| [v2.2.5](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.5) | Stable GUI release |
| [v2.2.4](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.4) | Stable GUI release |
| [v2.2.3](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.3) | Stable GUI release |
| [v2.2.2](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.2) | Stable GUI release |
| [v2.2.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.1) | Stable GUI release |
| [v2.2.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.0) | GUI stable release |
| [v2.1.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.1.0) | GUI stable release |
| [v2.0.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.0.0) | GUI stable release |
| [v2.0.0-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.0.0-beta.1) | GUI prerelease |
| [v1.3.0-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.3.0-beta.1) | GUI prerelease |
| [v1.2.2-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/tree/v1.2.2-beta.1) | GUI test tag |
| [v1.2.1-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.2.1-beta.1) | GUI prerelease |
| [v1.2.0-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.2.0-beta.1) | GUI prerelease |
| [v1.1.1-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/tree/v1.1.1-beta.1) | GUI test tag |
| [v1.1.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.1.0) | Stable scripts |
| [v1.1.0-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.1.0-beta.1) | Foxo script prerelease |
| [v1.0.2](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.0.2) | Stable scripts |
| [v1.0.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.0.1) | Stable scripts |
| [v1.0.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.0.0) | Stable scripts |

</details>

To investigate combat stutter, select the CN client, set a one-second sampling interval, and choose **Record metrics**. For a longer comparison, select 360 or 480 minutes and revisit the same scene after a fresh start, after extended play, and after restarting the game.

One-click PowerShell toolkit for the **mainland-CN server** of Azur Promilia (蓝色星原：旅谣, operated by Manjuu) that fixes two well-known PC issues:

1. **The system drive gets endlessly filled with shader cache** — every launch re-writes `450 MB of `ShaderProgramCodeCache` into `%TEMP%\manjuu` and never cleans up old files.
2. **Stutter** — the real bottleneck is CPU single-thread + RAM + the engine (a buggy DLSS implementation and a resource-hungry launcher), not the GPU.

The toolkit changes Windows settings and manages the shader cache. It does not inject code or modify game files.

## Screen translation with Foxo

**Translate screen** opens your configured copy of Foxo. To use v0.7.2, download it separately and select its folder.

1. If you already have Foxo v0.7.2, skip this step. Otherwise, extract the [Foxo ZIP](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip) to a writable folder.
2. The portable ZIP includes the Japanese–Simplified Chinese glossary and both Japanese OCR models.
3. Click **Translate screen**. If prompted, choose **Select folder and start** and select the folder containing `Foxo.exe`. The optimizer remembers it for the next launch. If you move Foxo, use **Foxo setup and location** in Options.

In Foxo, choose application-window translation and select the game window. By default, MyMemory receives recognized text that the glossary cannot match.

### Foxo FAQ

**Which ZIP should I download?**

Choose the optimizer alone if you already have Foxo or do not need translation. For a first installation with translation, extract the Full ZIP and keep the entire `Foxo/` folder.

**What if Translate screen does nothing or opens an older copy?**

Run `Foxo/Foxo.exe` from the extracted Full ZIP. If it starts, open **Options → Foxo setup and location** and select the folder containing that executable. If files are missing, verify the ZIP against SHA256SUMS.txt and extract it to a new folder.

**How do I update Foxo separately?**

Check for updates in Foxo under **Settings → Software updates**. To update a stable copy manually, close Foxo and replace only `Foxo.exe` using the standalone download above. Keep your settings, glossary and models.

**What if a model fails to load or no text is recognized?**

Check for model files in `models/ocr/` next to `Foxo.exe`. If missing, extract the Full ZIP again. If the model loads, reselect the game window and compare both Japanese models under **Settings → Performance** using a clear Japanese menu.

## Server coverage

This project is **CN-first** (Manjuu, client `AzurPromilia.exe` / `launcher.exe`, cache `%TEMP%\manjuu`; legacy `%TEMP%\manju` also handled) and has been tested on a real CN install.

## Legacy PowerShell scripts

The instructions below apply to the BAT and PowerShell files in the repository. The v2.3.1 GUI ZIP does not include BAT files. Follow [Quick start](#quick-start) to run `Optimizer.exe`.

### Script overview

Double-click `性能监控.bat` while playing to capture CPU, memory, and GPU metrics for five minutes. The CSV is saved in the project folder.

- **一键启动 (Start menu script)** — one-click menu: clean only / optimize only
- **清理缓存** — standalone cache cleaner with full auto-detection (no hardcoded paths)
- **性能优化 / 性能恢复** — High performance power plan, high game priority, and one-command restore
- **系统设置** — one-time admin setup: Defender exclusions + an attempt to disable the current user Game DVR capture setting
- **迁移缓存到其他盘** — move the cache off the system drive with junctions (idempotent)
- **登录自愈** — logon scheduled task that auto-repairs the junctions
- **缓存监控 / 性能诊断** — measure cache writes and find your bottleneck

### Using the script menu

In the scripts folder, double-click `一键启动.bat`, then choose **1** in the tools list. After an operation, the mode menu reopens. Enter **0** to return to the tools list.

For CN, open the official launcher yourself and select **4** in the mode menu to apply performance settings. The tool reads back the current user Game DVR capture setting to verify the value is 0. This check does not confirm that an active recording has stopped.

```powershell
.\一键启动.bat 迁移缓存到其他盘   # optional: move cache off C:
.\一键启动.bat           # open the tools list, then choose 1
```

## Restore settings and cache location

Close the game and launcher, then double-click `一键还原.bat`.

- **1** Restore everything (default when you press Enter)
- **2** Restore the power plan and game process priority only
- **3** Restore the cache location only
- **0** Exit

For cache restoration, review the junctions and logon repair tasks, then type `YES`. Existing cache files on the destination drive are kept. To remove Defender exclusions, run `.\一键启动.bat 系统设置 -Remove` as an administrator.

## Notes

- Deleting the cache is safe; the game regenerates it. Account/saves unaffected.
- Windows 10 / 11, PowerShell 5.1 (UTF-8 with BOM scripts).
- Windows 11: on Modern Standby (S0) laptops the High performance plan may be missing — the scripts fall back automatically; if it still fails, set Settings > System > Power mode to "Best performance".
- Mode 3 and standalone optimization that waits for the game request administrator privileges when needed. Cache cleanup, detection, and power-plan-only mode do not request elevation.

Dual license: the **code** (`.ps1` / `.psm1` / `.bat`) is licensed under [PolyForm Noncommercial License 1.0.0](LICENSE-PolyForm-Noncommercial-1.0.0.md); the **docs** are licensed under [CC BY-SA 4.0](LICENSE).

**Q: How are the scripts signed?**
The PowerShell scripts and modules carry a self-signed Authenticode signature. Windows does not trust this publisher by default. The release includes the public [AzurPromilia-CodeSigning.cer](AzurPromilia-CodeSigning.cer) certificate and the `SHA256SUMS.txt` checksum manifest covering the BAT launchers and the other package files. See [Verify and trust the self-signed certificate](docs/SIGNING.en.md).

## Playing both CN and international servers

The CN GUI (`Optimizer.exe`) scans for CN, JP, TW, and KR installations on startup. If it finds more than one client, open **Game client** and select the client you want to optimize. You can also choose a custom installation folder here. In compatibility mode, selecting JP locks **Keep launcher** on so the game stays open.

Cache previews, cleanup, and migration cover all servers by default. Select **CN only** in the client menu to narrow the scope. If CN and TW share a cache directory, clearing it affects both clients. Restoring the original cache location checks for migrated directories across all regions.

Double-click `一键启动-全服.bat` if you play on both CN and international servers. In compatibility mode, the all-server entry keeps the JP launcher open to prevent the game from exiting with it. If you only play on international servers, see the [international repository](https://github.com/ExpGiftia/azur-promilia-optimizer).

### Source-based Foxo integration in the all-server BAT

The all-server launcher offers option **5** to optimize and start the Japanese client and Foxo. Install Foxo separately using the [Foxo installation guide](https://github.com/ExpGiftia/Foxo#readme). In the Foxo directory, create a Python 3.12 environment with `py -3.12 -m venv .venv312` and install dependencies with `.venv312\Scripts\python.exe -m pip install -r requirements.txt`.

Set `AZUR_FOXO_HOME` to the Foxo directory for your Windows user, then reopen the optimizer. In PowerShell, use `[Environment]::SetEnvironmentVariable("AZUR_FOXO_HOME", "path to Foxo", "User")`. If unset, it looks for `work\Foxo` next to the optimizer directory. Option 5 checks Python and core dependencies and returns to the menu if they are unavailable. Select application-window translation in Foxo and bind the game window manually. A borderless window is recommended.

Online translation services receive recognized text. Check your selected provider's privacy policy and limits. OCR accuracy, positioning, and latency still require validation in the game.
