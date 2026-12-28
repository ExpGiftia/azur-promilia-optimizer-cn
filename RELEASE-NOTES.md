## v2.3.1 LTSC · 国服 · Windows x64

**简体中文** · [English](./RELEASE-NOTES.en.md) · [使用说明](./README.md#快速开始)

[简体中文 ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-zh-CN.zip) · [English ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-en.zip) · [SHA-256](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/SHA256SUMS.txt)

> [!IMPORTANT]
> **请完整解压 ZIP，再双击 `Optimizer.exe`。** 请将 `Optimizer.exe`、`SHA256SUMS.txt` 和 `SHA256SUMS.txt.p7s` 保留在同一目录。
>
> 如果启动自检失败，请重新下载完整 ZIP，解压到新文件夹。确认新版运行正常前，请保留上一版以便回退。

### 更新内容

- **启动自检**　启动时先离线验证清单签名，再核对 `Optimizer.exe` 的 SHA-256。校验范围包括程序内嵌的组件。
- **更新校验**　安装前核对原签名证书、安装包语言、版本和文件哈希，写入后再次核验。写入或复核失败时，工具会停止更新并尝试恢复原文件。
- **内存盘**　登录重建和定时清理任务由内置的 `RamTask.exe` 在后台运行，无需单独下载或手动启动。

### 快速开始

1. 下载所需语言的 ZIP，将全部文件解压到有写入权限的新文件夹，双击 `Optimizer.exe`。
2. 首次运行时，在左侧选择「快速开始」，按提示完成新手教程。中途退出后，下次打开时会再次显示教程。之后可从「设置 → 新手教程」重看。
3. 在「游戏客户端」中选择国服客户端，点击「优化并启动游戏」。默认打开官方启动器，再点击「开始游戏」即可。

如果游戏已经在运行，点击「性能优化」即可应用设置，无需重启游戏。

**直接启动游戏**

在「设置」中取消勾选「兼容模式（使用官方启动器）」，等待 15 秒后确认，再点击「优化并启动游戏」。如果登录或更新需要官方启动器，请重新勾选此选项。直接启动仅通过模拟客户端测试。

**画质与高级设置**

请在游戏内手动调整画质。建议先选择「极高」，将帧率上限设为 120 FPS，关闭垂直同步和 DLSS，选择 FSR。

选择「高级设置」后，确认框默认选中「返回」。点击「继续」后需依次确认两次，每次等待 3 秒。随后可查看画质、缓存迁移、内存盘、性能记录和还原说明。

### 内存盘使用说明

操作前请先退出游戏和启动器。**如果已用旧版创建内存盘，请先用旧版还原，再用新版重新创建**，以更新登录时使用的后台组件。

创建、手动启动和登录重建前，工具会检查缓存路径。如果识别到之前迁移的目录联接，工具会将缓存路径还原为当前用户 `%TEMP%` 下的普通目录，并停用对应的旧迁移自愈任务。迁移盘上的原文件会保留。遇到备份冲突或无法确认的链接时，操作会停止。

### 签名与屏幕翻译

**Windows 默认可能提示发行者不受信任。** 工具使用自签名证书，不会修改系统信任设置。如需手动导入，请先核对证书的 SHA-256。[自签名证书核验与信任](./docs/SIGNING.cn.md)

**Foxo v0.7.2** · 日文转简体中文 · [Windows x64 完整便携包](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip) · [更新程序](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo.exe)
