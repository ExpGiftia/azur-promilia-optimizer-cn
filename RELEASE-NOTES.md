## v2.3.1 LTSC

**Mirror酱限制版 · 仅优化**

请自行通过官方启动器进入国服，再点「仅优化」。未识别到游戏路径时仍可应用系统优化。内存盘后台任务可能弹出 PowerShell 窗口。

完整解压 ZIP，保留同目录的 Optimizer.exe、SHA256SUMS.txt 和 SHA256SUMS.txt.p7s。启动时离线验证清单签名和程序本体。自检失败时，请重新下载官方完整包并解压到新目录，保留上一版用于回退。

更新前核对签名证书、语言、版本与文件哈希。安装完成前再次校验写入结果，校验失败时停止并尝试恢复。

Mirror酱提供限制版，GitHub 同步期间也可能提供相同附件。请以解压后 README 中的版本标识为准。

**Foxo v0.7.2** · 日文转简体中文 · [Windows x64 完整便携包](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip) · [更新程序](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo.exe)

**简体中文** · [English](RELEASE-NOTES.en.md)

首次打开时，请先完成主窗口内的新手教程。中途退出，下次仍会打开教程。完成后可在「设置 → 新手教程」重看。

推荐从左侧「快速开始」进入。按提示把游戏画质设为「极高」，帧率上限设为 120 FPS，关闭垂直同步和 DLSS，选择 FSR。画质需要在游戏里手动设置。

选择「高级设置」会先弹出确认框。默认按钮为「返回」。点击「继续」后，需依次确认两次，每次等待 3 秒。随后可逐项查看画质、缓存迁移、内存盘、性能记录和还原说明。

退出游戏和启动器后再操作内存盘。创建、手动启动和登录重建前，工具会检查缓存路径。识别到已迁移的链接时，先将路径还原为当前用户 %TEMP% 下的普通目录，停用对应的旧迁移自愈任务，保留迁移盘原文件。遇到备份冲突或无法确认的链接时停止。

旧版已安装内存盘的用户，请先用旧版还原，再用新版重新创建，才能更新登录重建脚本。

| 安装包 | Windows x64 |
| --- | --- |
| zh-CN | `AzurPromilia-CN-Optimizer-GUI-v2.3.1-zh-CN.zip` |
| en | `AzurPromilia-CN-Optimizer-GUI-v2.3.1-en.zip` |
