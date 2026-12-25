> [!WARNING]
> **Please [download the v2.3.0 LTSC ZIP again](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.3.0). This update fixes a PowerShell window that could briefly appear during background RAM disk tasks.**
>
> The version number is the same. Extract the ZIP into a new folder and run the new `Optimizer.exe`. If you already use a RAM disk, close the game and launcher, then select **RAM disk → Start RAM disk** once to update the scheduled tasks.

## v2.3.0 LTSC

> Windows x64 GUI stable release. Verify the ZIP against SHA256SUMS.txt. Extract into a new folder and run Optimizer.exe. Keep your previous installation and recovery files. This build uses the project’s original self-signed certificate. Windows may show an untrusted publisher by default. This package excludes Foxo and BAT tools.

**Foxo v0.7.2** · Japanese to Simplified Chinese · [Windows x64 portable ZIP](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip) · [Update EXE](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo.exe)

[简体中文](RELEASE-NOTES.md) · **English**

Complete the in-window guide before using the dashboard. Closing it early brings it back on the next launch. Replay it from Settings.

Choose Quick start on the left. In the game, select Very High graphics and 120 FPS, turn off VSync and DLSS, and select FSR. The guide leaves your settings unchanged.

Advanced opens a confirmation with Go back selected. Choose Continue, then confirm twice after two separate three-second waits. The guide covers graphics, cache migration, RAM disk, recording and recovery steps.

Select your CN client and click **Optimize & launch game**. The default uses the official launcher. To start the game directly, disable **Compatibility mode (official launcher)** in Settings and confirm. If a distribution requires its launcher for updates or sign-in, turn compatibility mode back on. You can also start the game manually and apply optimization from Performance. Direct launch has been tested with simulated clients only.

Close the game and launcher first. Setup, manual start and logon rebuild check for migrated cache links before mounting the RAM disk. Recognized paths return to normal directories under the current user’s %TEMP%. The old migration repair task is disabled and files on the original drive stay intact. Conflicting backups or unknown links stop the operation.

If you installed a RAM disk with an earlier version, restore it with that version and set it up again to update the logon worker.

Launch tests used simulated clients. Live game sessions and physical RAM disk mounts are pending. Update checks are manual in this build.

| Packages | Windows x64 |
| --- | --- |
| zh-CN | `AzurPromilia-CN-Optimizer-GUI-v2.3.0-zh-CN.zip` |
| en | `AzurPromilia-CN-Optimizer-GUI-v2.3.0-en.zip` |

If you already have the unsigned build of this version, extract the signed package into a new folder.
