> **Windows 默认可能显示发行者不受信任。** 这是自签名证书的信任限制，工具不会修改 Windows 信任设置。请先核对证书 SHA-256，再按需手动导入。 [自签名证书说明](docs/SIGNING.cn.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## 本版变化

国服图形界面测试版 `v1.2.2-beta.1` 加入卡顿监控。点击「性能监控」，可把所选游戏和安装盘的读数记入同一份性能 CSV。

- `GamePID`、`GameAge_s` 标明游戏进程和运行秒数。游戏退出后整机指标继续记录，重启同一安装目录的游戏后会自动接上新进程。
- `GameWorkingSet_MiB`、`GamePrivateCommit_MiB` 分别记录当前工作集和私有提交内存。比较长时间游玩前后的趋势时，可在「设置」中选择 360 或 480 分钟。
- `GameRead_MiBps`、`GameReadOps_per_s` 记录游戏进程的平均读取速率和读取次数。`DriveReads_per_s`、`DriveAvgRead_ms` 则记录整个安装盘的读取活动，包含其他程序的读盘。排查战斗卡顿时，可选择 1 秒采样，记下卡顿时间后对照 CSV。
- 无法获取的读数会留空。读取速率需要连续两个有效样本，游戏重启后重新计算。录制期间，另一个优化器窗口仍可执行维护操作。

秒级采样可能错过单帧卡顿，内存曲线也不能单独证明内存泄漏。

## 快速开始

将测试版 EXE 保存到可写入的目录并运行，默认使用简体中文，可在设置中切换 English。[下载 Optimizer.exe](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/raw/refs/tags/v1.2.2-beta.1/bin/Optimizer.exe)
