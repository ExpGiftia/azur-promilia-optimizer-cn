## v2.2.1

关闭兼容模式后，仍由官方启动器启动游戏。优化器会保留启动器，且不会向游戏传入参数。

> **Windows 默认可能显示发行者不受信任。** 这是自签名证书的信任限制，工具不会修改 Windows 信任设置。请先核对证书 SHA-256，再按需手动导入。 [自签名证书说明](docs/SIGNING.cn.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## 本版变化

- 关闭兼容模式时，优化器会不带参数打开官方启动器。
- 找不到官方启动器时会提示检查安装目录。游戏已在运行时，再次点击启动不会打开第二个游戏进程。
- Windows 资源管理器和优化器主窗口现在显示同一个项目图标。

## 快速开始

下载本语言的 ZIP，完整解压到可写入的目录，运行 `Optimizer.exe`。遇到问题可在「运行日志」右上角展开菜单导出日志。反馈时请附区服、操作步骤和错误码，并先检查日志中的个人路径。

[使用说明 · v2.0.0](docs/GUI-v2.0.0.md)

[前往 Mirror 酱下载国服版](https://mirrorchyan.com/zh/projects?rid=azur-promilia-optimizer-cn)
