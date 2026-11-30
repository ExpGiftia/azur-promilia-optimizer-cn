# 蓝色星原：旅谣 国服优化工具

[![简体中文](https://img.shields.io/badge/Language-简体中文-b07219)](RELEASE-NOTES.md) [![English](https://img.shields.io/badge/Language-English-2ea44f)](RELEASE-NOTES.en.md)

Windows PC 优化工具，提供着色器缓存清理、目录迁移和游戏运行优化。

## 本版变化

- 国服和全服提供独立的 BAT 入口。
- 交互模式完成清理或优化后会返回模式菜单，输入 **0** 退出当前菜单。
- 新增独立的还原入口，可恢复已记录的电源计划，并将运行中的游戏进程优先级调回“正常”。
- 还原菜单提供全部还原、只还原性能设置、只恢复缓存位置三种选项。直接按 Enter 默认选择全部，涉及缓存位置时输入 YES 确认，迁移盘上的已有缓存文件会保留。

## 快速开始

完整解压后，双击对应的 BAT 文件。

| 文件 | 用途 |
|---|---|
| 一键启动.bat | 国服工具菜单。选择 **1** 进入模式菜单。 |
| 一键启动-全服.bat | 直接打开全服模式菜单。选择启动模式后再选服务器。 |
| 一键还原.bat | 恢复电源计划和游戏进程优先级。 |

## 服务器支持

国服入口面向国服客户端。全服入口支持国服、日服、韩服和台服的自动检测。韩服客户端尚未实机验证。

国服游戏主窗口就绪后，脚本会尝试关闭已确认的国服启动器。全服入口保留日服启动器，以免游戏一同退出。

## 备注

- 需要 Windows 10 或 11 和 Windows PowerShell 5.1。
- 计划任务、缓存目录联接和 Defender 排除项各有单独的管理步骤。完整说明见 [中文 README](README.md)。
- [代码：PolyForm Noncommercial 1.0.0](LICENSE-PolyForm-Noncommercial-1.0.0.md) · [文档：CC BY-SA 4.0](LICENSE)
