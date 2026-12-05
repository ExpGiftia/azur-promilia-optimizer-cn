# Mac 支持现状与测试招募

**结论：Apple 芯片暂时跑不了 PC 客户端；唯一可测的 Mac 路线是 Intel Mac + Boot Camp 装 Windows 10。急需 Intel x86 Mac 测试者。**

本页属于 `test/mac-support` 分支及对应的预发布版本。优化器本身是 Windows 程序，代码没有改动；在 Boot Camp 的 Windows 里它就是一个普通 Windows 程序。

## 一句话结论

| Mac | 结果 |
|---|---|
| Apple 芯片（M1–M5）+ CrossOver / FineWine | **被 ACE 拦截。** 反作弊以 `1-1811-0` 拒绝 ARM 宿主：“安全系统不支持当前架构的处理器，请更换 x86 架构设备”。 |
| Apple 芯片 + CrossOver（Rosetta 2） | 能过架构判定（ACE 看到 x86-64）。早期版本死在 Rosetta 信号处理：`rosetta error: unexpectedly need to EmulateForward on a synchronous exception`；2026-12-05 用第三方终末地补丁版复测，游戏能启动、不再出现 `1-1811-0`，但始终不出画面。**不可用。** |
| Apple 芯片 + Boot Camp | **不可能。** Apple 芯片没有 Boot Camp。 |
| **Intel Mac + Boot Camp Windows 10** | **唯一可测路线。** 原生 x86-64 Windows：没有 Rosetta、没有 Wine、没有架构检查。 |

**2026-12-05 补测结论。** 补丁版 CrossOver 确实过了 ACE 架构检查：游戏进程启动、Unity 初始化、SDK 走到 `SDK Init`，没有 `1-1811-0` 弹窗；随后画面持续全黑 20 分钟以上，进程仍在 30–34 % CPU 空转，Vulkan 实例被销毁，始终没有登录界面。该配置**不稳定、不推荐**——具体键值、可疑点和封号风险见[实验记录](MAC-WINE-2026-12-05.md)。

## Apple 芯片为什么被挡

1. **ARM 原生 Wine（FineWine）**：ACE 读到 ARM64 宿主，直接 `1-1811-0`。换 DXMT / D3DMetal / MoltenVK 都不会改变。
2. **Rosetta 2 下的 Wine（CrossOver）**：ACE 接受 x86-64 进程，但 Rosetta 无法交付保护壳/ACE 依赖的某些异常。已观测到的原文：
   ```
   rosetta error: unexpectedly need to EmulateForward on a synchronous exception
   x86_rip=... x86 instruction bytes: ...（普通函数序言）
   ```
   《终末地》的补丁版 CrossOver 修了两处 Rosetta bug 和新的 `ACE-CORE` 驱动，但只验证过一款游戏，不能保证对本作有效。
3. **客户端同时带 `ACE-BASE.sys` 和 `ACE-CORE*.sys`**（我们抽查的日服样本为 `ACE-CORE 27.6.2606.411`）。这些是内核驱动，Wine 需要逐个补齐它们调用的导出。

## 需要什么样的测试者

需要一台支持 macOS 26（Tahoe，最后一个支持 Intel 的版本）的 **Intel Mac**：

- MacBook Pro 16 英寸 2019（Radeon Pro 5500M / 5600M）
- MacBook Pro 13 英寸 2020 四雷雳口
- iMac 27 英寸 2020（Radeon Pro 5700 / 5700 XT）
- Mac Pro 2019

请提供：

1. 具体机型、CPU、显卡、显存、内存。
2. macOS 版本、Boot Camp 里 Windows 的版本（`winver`）。
3. 显卡驱动版本（AMD / Boot Camp）。
4. 官方启动器能否到登录界面；不能的话，第一条错误原文。
5. 同一时段的启动器日志 `AppData\logs\main.log`。
6. `C:\Program Files\AntiCheatExpert` 下 ACE 的版本与哈希。
7. 登录界面（或报错弹窗）截图，画面里要能看清系统时间。

## 测试步骤（摘要）

1. Boot Camp 助理 → Windows 10 22H2 x64 ISO → 分区 **≥ 200 GB**。
2. 装 Boot Camp 驱动，再更新 AMD 显卡驱动。
3. **关闭** 内核隔离/内存完整性、Hyper-V、虚拟机平台、WSL、Windows 沙盒。
4. 安装国服客户端（或把已有的约 80 GB 安装目录经 exFAT 盘拷过来）。
5. **以管理员身份**运行启动器，允许 ACE 装驱动/服务，点“启动游戏”。
6. 用 [`bootcamp-capture.ps1`](bootcamp-capture.ps1) 留证：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\bootcamp-capture.ps1 -WatchMinutes 10 -Screenshot
   ```

## 这个分支加了什么

- 本状态页与测试步骤。
- `bootcamp-capture.ps1`：只读采集系统/显卡/驱动/ACE/游戏日志，可选每 5 秒采样进程和截屏。

它**不修改**优化器和游戏。只要 ACE 还在 Apple 芯片上拦截客户端，就不会做 macOS 原生版优化器。

## 反馈方式

在本仓库开 issue，附机型、macOS/Windows 版本、显卡驱动和采集文件。日志里的个人路径请先删掉。

## 范围与风险

这是在官方未列出的硬件组合上做兼容性测试，可能违反游戏用户协议。不涉及绕过 ACE：目标是原版 Windows + 原版客户端。
