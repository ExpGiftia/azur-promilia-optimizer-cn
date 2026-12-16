## v2.2.7

> Windows x64 图形界面正式版。请用 SHA256SUMS.txt 核对下载包。完整游戏实测待完成。请解压至全新目录，保留稳定版及其还原记录。本次仅通过 GitHub 手动下载，不含 BAT 工具。

**简体中文** · [English](RELEASE-NOTES.en.md)

优化失败后选择「仅启动」时，工具会先撤销本次设置变更，再等待游戏进程出现。兼容模式下，检测到官方启动器也视为启动成功。

图形界面会跨会话保存首次修改前的 Game DVR 捕获设置。「仅还原性能设置」和「全部还原」会恢复原值，原先没有该项时则删除工具写入的值。手动改成非零值的设置会保留。旧版本未记录的原值无法追溯。

国服官服和渠道服仍需手动启动游戏，再选择「仅优化」。

### [Windows x64 v2.2.7](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.7) · [SHA-256](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/SHA256SUMS.txt)

| 界面语言 | 仅优化器 | 完整包 · Optimizer + Foxo v0.6.2 |
| --- | --- | --- |
| 简体中文 | [GUI · zh-CN](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Windows-x64-v2.2.7-zh-CN.zip) | [Full · zh-CN](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Optimizer-Foxo-Full-v2.2.7-zh-CN.zip) |
| English | [GUI · en](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Windows-x64-v2.2.7-en.zip) | [Full · en](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Optimizer-Foxo-Full-v2.2.7-en.zip) |

任选一个 ZIP 解压到新目录，运行 `Optimizer.exe`。完整包内含 Foxo v0.6.2，支持日文转简体中文。点击「屏幕翻译」或运行 `Foxo/Foxo.exe` 即可使用。两种包均不含 BAT 脚本。

单独下载 Foxo v0.6.2 · [完整便携包](https://github.com/ExpGiftia/Foxo/releases/download/v0.6.2/Foxo-OCR-JP-win-x64-v0.6.2.zip) · [更新程序](https://github.com/ExpGiftia/Foxo/releases/download/v0.6.2/Foxo.exe)
