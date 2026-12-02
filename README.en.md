# Azur Promilia CN-Server Optimizer (PC)

[![简体中文](https://img.shields.io/badge/Language-简体中文-b07219)](README.md) [![English](https://img.shields.io/badge/Language-English-2ea44f)](README.en.md)
[![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC%20BY--SA%204.0-lightgrey)](LICENSE) [![Code: PolyForm Noncommercial 1.0.0](https://img.shields.io/badge/Code-PolyForm%20Noncommercial%201.0.0-blue)](LICENSE-PolyForm-Noncommercial-1.0.0.md)

**Project overview videos (YouTube)** · [中文](https://youtube.com/watch?v=0kyk1XeCL9o&feature=youtu.be) · [English](https://www.youtube.com/watch?v=WTBhEeQLDuM) · [日本語](https://www.youtube.com/watch?v=DDmrg0ne4tQ)

> **Windows may still report an untrusted publisher by default.** This is a trust limitation of self-signed certificates. The tool does not change Windows certificate trust settings.
>
> To trust the signature for your Windows user account, verify the certificate’s SHA-256 hash before importing it manually. [Verify and trust the self-signed certificate](docs/SIGNING.en.md)

One-click PowerShell toolkit for the **mainland-CN server** of Azur Promilia (蓝色星原：旅谣, operated by Manjuu) that fixes two well-known PC issues:

1. **The system drive gets endlessly filled with shader cache** — every launch re-writes ~450 MB of `ShaderProgramCodeCache` into `%TEMP%\manjuu` and never cleans up old files.
2. **Stutter** — the real bottleneck is CPU single-thread + RAM + the engine (a buggy DLSS implementation and a resource-hungry launcher), not the GPU.

The toolkit changes Windows settings and manages the shader cache. It does not inject code or modify game files.

[Stable scripts v1.1.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.1.0) · [GUI prerelease v1.2.1-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.2.1-beta.1) · [Stutter monitoring test build v1.2.2-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/tree/v1.2.2-beta.1)

<details>
<summary>All versions, newest version number first</summary>

| Version | Distribution |
| --- | --- |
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

## Server coverage

This project is **CN-first** (Manjuu, client `AzurPromilia.exe` / `launcher.exe`, cache `%TEMP%\manjuu`; legacy `%TEMP%\manju` also handled) and has been tested on a real CN install.

## What's included

Double-click `性能监控.bat` while playing to capture CPU, memory, and GPU metrics for five minutes. The CSV is saved in the project folder.

- **一键启动 (Start menu script)** — one-click menu: clean only / clean + optimize + launch / optimize + launch / optimize only
- **清理缓存** — standalone cache cleaner with full auto-detection (no hardcoded paths)
- **性能优化 / 性能恢复** — High performance power plan, verified CN launcher closure after the game window is ready, high game priority, and one-command restore
- **系统设置** — one-time admin setup: Defender exclusions + an attempt to disable the current user Game DVR capture setting
- **迁移缓存到其他盘** — move the cache off the system drive with junctions (idempotent)
- **登录自愈** — logon scheduled task that auto-repairs the junctions
- **缓存监控 / 性能诊断** — measure cache writes and find your bottleneck

## Quick start

Extract the entire ZIP, double-click `一键启动.bat`, then choose **1** in the tools list. After an operation, the mode menu reopens. Enter **0** to return to the tools list.

During launch, the launcher process and game process are separate steps. Wait for the game process after the launcher opens and review the console messages. The tool reads back the current user Game DVR capture setting to verify the value is 0. This check does not confirm that an active recording has stopped.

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
- Modes 2 and 3 and standalone optimization that waits for the game request administrator privileges when needed. Cache cleanup, detection, and power-plan-only mode do not request elevation.

Dual license: the **code** (`.ps1` / `.psm1` / `.bat`) is licensed under [PolyForm Noncommercial License 1.0.0](LICENSE-PolyForm-Noncommercial-1.0.0.md); the **docs** are licensed under [CC BY-SA 4.0](LICENSE).

**Q: How are the scripts signed?**
The PowerShell scripts and modules carry a self-signed Authenticode signature. Windows does not trust this publisher by default. The release includes the public [AzurPromilia-CodeSigning.cer](AzurPromilia-CodeSigning.cer) certificate and the `SHA256SUMS.txt` checksum manifest covering the BAT launchers and the other package files. See [Verify and trust the self-signed certificate](docs/SIGNING.en.md).

Cleanup targets `.spcb` files in the active shader cache and preserves RAM-cache backups and crash logs.

## Playing both CN and international servers

Double-click `一键启动-全服.bat` if you play on both CN and international servers. The all-server entry keeps the JP launcher open to prevent the game from exiting with it. If you only play on international servers, see the [international repository](https://github.com/ExpGiftia/azur-promilia-optimizer).

### JP screen translation with Foxo

Open `一键启动-全服.bat` as a standard user and select **5**. The optimizer requests UAC for the game optimization step, keeps the JP launcher open and starts Foxo from the original user session. For a regular JP launch, select **3** and choose JP.

Install 64-bit Python 3.12 and download the [Foxo source](https://github.com/miaoyu2233/Foxo#readme) separately. Open PowerShell in the Foxo folder that contains `requirements.txt` and run the following commands.

~~~powershell
py -3.12 -m venv .venv312
.\.venv312\Scripts\python.exe -m pip install -r requirements.txt
[Environment]::SetEnvironmentVariable('AZUR_FOXO_HOME', (Get-Location).Path, 'User')
~~~

Reopen the BAT launcher after setting the environment variable. Without it, the optimizer looks for `work\Foxo` next to its own directory. In Foxo, choose application-window translation, bind the `AzurPromiliaJP` window, then select Japanese → Simplified Chinese and a translation service. Online providers receive the recognized text.
