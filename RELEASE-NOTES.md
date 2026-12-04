## v2.2.2

可以在「设置」中切换官方启动器和游戏直启两种方式。

> **Windows 默认可能显示发行者不受信任。** 这是自签名证书的信任限制，工具不会修改 Windows 信任设置。请先核对证书 SHA-256，再按需手动导入。 [自签名证书说明](docs/SIGNING.cn.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## 本版变化

- 默认开启兼容模式，点击「优化并启动游戏」会打开官方启动器。关闭后，优化器会将 `-start=azurpromilia_launcher` 传给所选区服的游戏主程序，直接启动游戏。
- 直启时「保留启动器」开关不可用。需要更新、登录或直启失败时，请重新开启兼容模式。
- 游戏已运行时，切换模式不会重启游戏。退出游戏后，下次启动使用新设置。

## 快速开始

下载本语言的 ZIP，完整解压到可写入的目录，运行 `Optimizer.exe`。遇到问题可在「运行日志」右上角展开菜单导出日志。反馈时请附区服、操作步骤和错误码，并先检查日志中的个人路径。

[使用说明 · v2.0.0](docs/GUI-v2.0.0.md)

[前往 Mirror 酱下载国服版](https://mirrorchyan.com/zh/projects?rid=azur-promilia-optimizer-cn)
