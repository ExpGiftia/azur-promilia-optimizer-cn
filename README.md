# 蓝色星原：旅谣 国服优化工具（PC）

[![简体中文](https://img.shields.io/badge/Language-简体中文-b07219)](README.md) [![English](https://img.shields.io/badge/Language-English-2ea44f)](README.en.md)
[![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC%20BY--SA%204.0-lightgrey)](LICENSE) [![Code: PolyForm Noncommercial 1.0.0](https://img.shields.io/badge/Code-PolyForm%20Noncommercial%201.0.0-blue)](LICENSE-PolyForm-Noncommercial-1.0.0.md)

**项目介绍视频 (YouTube)** · [中文](https://youtube.com/watch?v=0kyk1XeCL9o&feature=youtu.be) · [English](https://www.youtube.com/watch?v=WTBhEeQLDuM) · [日本語](https://www.youtube.com/watch?v=DDmrg0ne4tQ)

> **Windows 默认仍会显示发行者不受信任。** 这是自签证书的信任限制。工具不会修改 Windows 的证书信任设置。
>
> 如果要让当前 Windows 用户信任此签名，请先核对证书 SHA-256，再按需手动导入。 [自签名证书核验与信任](docs/SIGNING.cn.md)

一键解决《蓝色星原：旅谣》**国服** PC 端最常被反馈的两个问题：

1. **系统盘被着色器缓存无限塞满**：每次启动游戏都会把约 **450 MB** 的 `ShaderProgramCodeCache` 重新写进 `%TEMP%\manjuu`，而且不会清理旧文件。玩上几天就可能浪费数 GB 空间，还白白消耗 SSD 写入寿命。
   - 参考视频：[你的C盘正在被蓝色星原无限塞屎（Bilibili）](https://www.bilibili.com/video/BV1C714zyEs7/)
2. **卡顿**：瓶颈**不是显卡**，而是 CPU 单线程 + 内存 + 引擎本身。启动器在后台抢 CPU/内存、DLSS 有 bug、游戏越玩越卡（内存泄漏）。
   - 参考视频：[技术分析：性能问题究竟因何而起？](https://www.bilibili.com/video/BV1xv1Nz9Ewf)、[为什么关掉游戏启动器，游戏能够变流畅？](https://www.bilibili.com/video/BV1js11zXEBd)

[脚本正式版 v1.1.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.1.0) · [GUI 预发布版 v1.2.1-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.2.1-beta.1) · [卡顿监控测试版 v1.2.2-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/tree/v1.2.2-beta.1)

<details>
<summary>查看全部版本（按版本号从高到低）</summary>

| 版本 | 发布方式 |
| --- | --- |
| [v1.2.2-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/tree/v1.2.2-beta.1) | GUI 测试标签 |
| [v1.2.1-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.2.1-beta.1) | GUI 预发布版 |
| [v1.2.0-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.2.0-beta.1) | GUI 预发布版 |
| [v1.1.1-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/tree/v1.1.1-beta.1) | GUI 测试标签 |
| [v1.1.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.1.0) | 脚本正式版 |
| [v1.1.0-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.1.0-beta.1) | Foxo 脚本预发布版 |
| [v1.0.2](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.0.2) | 脚本正式版 |
| [v1.0.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.0.1) | 脚本正式版 |
| [v1.0.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.0.0) | 脚本正式版 |

</details>

## 服务器支持

本项目**以国服为主**（Manjuu 直营，客户端 `AzurPromilia.exe` / `launcher.exe`，缓存目录 `%TEMP%\manjuu`，旧版本 `%TEMP%\manju` 同样兼容），已在真实国服安装上完成实测（缓存目录、进程名、启动器行为均验证）。

## 安全性（重要）

游戏内置内核级反作弊 **腾讯 ACE**。本工具集只做**系统级、可回滚**的操作：

- 切换电源计划（高性能）
- 游戏主窗口就绪后关闭已确认身份的官方国服启动器
- 调整游戏进程优先级（Windows 标准 API）
- 尝试关闭当前用户的 Game DVR 后台捕获设置
- 添加 Windows Defender 排除项（避免实时扫描拖慢每次 450 MB 的缓存重写）
- 删除 / 迁移着色器缓存目录（游戏会自行重建）

**本工具不注入代码，也不修改游戏文件、内存、网络封包或存档。** 为避免触发腾讯 ACE，请勿在运行《蓝色星原：旅谣》的电脑上使用 **OptiScaler**、**ReShade** 等注入类工具。

## 目录结构

```text
一键启动.bat
一键还原.bat
tools/
docs/
```

## 快速开始

完整解压 ZIP 后，双击 `一键启动.bat`，在工具列表中选择 **1** 进入模式菜单。操作完成后会回到模式菜单，输入 **0** 可返回工具列表。

**首次使用（推荐顺序）：**

```powershell
# 1) 把缓存目录搬到别的盘（推荐；提示时直接回车用建议的盘）
.\一键启动.bat 迁移缓存到其他盘

# 2) 安装「登录自愈」：清理软件误删联接后，下次登录自动恢复
.\一键启动.bat 登录自愈 -Install

# 3) 一次性系统设置（会弹出 UAC）
.\一键启动.bat 系统设置

# 4) 打开工具列表，选择 1 进入模式菜单
.\一键启动.bat
```

## 一键启动 菜单

```
[1] 仅清理缓存（不优化、不启动游戏）
[2] 清理 + 优化 + 启动游戏（一次完成，推荐）
[3] 优化 + 启动游戏（不清理）
[4] 仅应用优化（切电源计划，不启动游戏）
[0] 退出
```

模式 2 会清理缓存、尝试应用性能设置并启动国服客户端。游戏主窗口就绪后，工具会尝试关闭已确认的国服启动器并设置游戏进程优先级。启动器进程出现后仍需要等待游戏进程，具体结果请查看控制台提示。

工具写入后会读回当前用户的 Game DVR 捕获设置，确认其值为 0。检查结果不会确认正在进行的录制是否已停止。

也可以带参数直接执行：

```powershell
.\一键启动.bat -Mode 2          # 一键全套
.\一键启动.bat -Mode 1 -DryRun  # 只预览清理量
.\一键启动.bat -DetectOnly      # 只打印检测结果
```

| 参数 | 说明 |
|---|---|
| `-Mode 1/2/3/4/0` | 跳过菜单直接执行对应模式 |
| `-DryRun` | 清理只预览、不删除 |
| `-WaitSeconds N` | 等待游戏进程出现的最长秒数（默认 180） |
| `-Priority High/AboveNormal/Normal` | 游戏进程优先级（默认 High） |
| `-KeepLauncher` | 不关闭启动器 |
| `-ShutdownWsl` | 顺带关闭 WSL2 释放内存 |

## 独立清理脚本

只想单独清理缓存（不动性能设置、不启动游戏）：

```powershell
.\一键启动.bat 清理缓存          # 清理
.\一键启动.bat 清理缓存 -DryRun  # 预览
```

它会**自动检测**：缓存目录（`%TEMP%\manjuu` / `%TEMP%\manju`）、游戏/启动器是否在运行、以及已安装客户端位置（注册表 + 磁盘扫描，仅供显示）。**没有任何写死的路径。** 删除缓存是安全的：游戏会重新生成，不影响账号和存档。若缓存已迁移到别的盘（是目录联接），清理只移除当前着色器目录中的 `.spcb` 文件，**保留联接和 RAM 缓存备份**。

## 各脚本一览

游戏运行时双击 `性能监控.bat`，默认采样 5 分钟，CSV 写入工具所在目录。

| 脚本 | 用途 | 何时运行 |
|---|---|---|
| 一键启动 | 清理 + 优化 + 启动一次完成 | 每次玩游戏 |
| 清理缓存 | 只清缓存 | 需要腾空间时 |
| 性能优化 | 只做优化（不启动游戏） | 游戏已在运行 / 已手动启动时 |
| 性能恢复 | 还原电源计划与优先级 | 玩完之后 |
| 系统设置 | Defender 排除 + 尝试关闭 Game DVR 捕获设置 | 一次性（管理员） |
| 性能诊断 | 采样 CPU/内存/GPU | 卡顿排查时 |
| 缓存监控 | 统计每次启动的写入量 | 想量化问题时 |
| 迁移缓存到其他盘 | 缓存搬到别的盘 | 一次性 / 联接丢失后 |
| 登录自愈 | 登录自动重建联接 | 一次性安装 |

## 游戏内设置建议（最重要）

- **关掉 DLSS**（这游戏的 DLSS 会掉帧、间歇卡顿），改用 FSR 或原生 + TAA；
- 关闭自适应/动态分辨率；
- 帧率上限锁到显示器刷新率；游戏内垂直同步关掉、改用驱动/G-Sync；
- 越玩越卡 = 内存泄漏，**整个游戏大退重进**最有效。

## 系统要求

- Windows 10 / 11（64 位）
- Windows PowerShell 5.1（系统自带）
- 脚本为 **UTF-8 with BOM** 编码，PowerShell 5.1 直接运行不会乱码
- **Windows 11 说明**：完全支持。现代待机（S0）笔记本可能没有「高性能」电源计划——脚本会自动改用「卓越性能」或创建该计划（需管理员）；若仍失败，请到 设置 > 系统 > 电源 把电源模式设为「最佳性能」。
- 模式 2、3 和等待游戏的独立性能优化会按需请求管理员权限。仅清理、仅查看检测结果和仅切换电源计划不会主动提权。

## 还原性能设置和缓存位置

退出游戏和启动器后双击 `一键还原.bat`。

- **1** 全部还原（默认，直接按 Enter）
- **2** 只还原电源计划和游戏进程优先级
- **3** 只恢复缓存位置
- **0** 退出

恢复缓存位置时，先核对列出的目录联接和登录自愈任务，再输入 `YES`。迁移盘上的已有缓存会保留。若要另行移除 Defender 排除项，请以管理员身份执行 `.\一键启动.bat 系统设置 -Remove`。

## 常见问题

**Q：清缓存会不会让加载变慢？**

不会——这游戏每次启动本来就会重写整份缓存（这就是那个 bug）。想保留缓存就用菜单模式 3。

**Q：检测不到国服客户端？**

检测会扫描注册表卸载信息和各固定磁盘的 `AzurPromilia` 文件夹。特殊安装位置请先手动启动游戏，再运行 `.\一键启动.bat 性能优化` 补做优化。

**Q：缓存又出现在 C 盘了？**

多半是清理软件删掉了目录联接。再运行一次 `.\一键启动.bat 迁移缓存到其他盘`，或安装 `登录自愈 -Install` 让系统在登录时自动修复。

**Q：如何核对脚本签名？**

PowerShell 脚本和模块带有自签名 Authenticode 签名。Windows 默认不信任该发行者。发布包内含公开证书 [AzurPromilia-CodeSigning.cer](AzurPromilia-CodeSigning.cer) 和 `SHA256SUMS.txt`，用于核对 BAT 入口与其他包内文件。

## 来源

- 视频：[BV1C714zyEs7](https://www.bilibili.com/video/BV1C714zyEs7/)、[BV1xv1Nz9Ewf](https://www.bilibili.com/video/BV1xv1Nz9Ewf)、[BV1js11zXEBd](https://www.bilibili.com/video/BV1js11zXEBd)
- [NGA：所有 PC 端玩家注意，检查 C 盘](https://ngabbs.com/read.php?tid=47997774)
- [NGA：非国服每次启动重生成着色器缓存](https://ngabbs.com/read.php?tid=47993201)
- [NGA：把大力水手(DLSS)关了会变流畅](https://ngabbs.com/read.php?tid=47577630)
- [NGA：可能找到解决卡顿的方法](https://ngabbs.com/read.php?tid=47583453)
- [TapTap：磁盘杀手 bug](https://www.taptap.cn/moment/875401334814149512)
- [知乎：公测后游玩体验/程序与性能](https://www.zhihu.com/question/2109019420349814610/answer/2109275828626510545)

## 许可证

双许可：**代码**（`.ps1` / `.psm1` / `.bat`）按 [PolyForm Noncommercial License 1.0.0](LICENSE-PolyForm-Noncommercial-1.0.0.md) 授权；**文档**按 [CC BY-SA 4.0](LICENSE) 授权。

## 同时游玩国服和国际服

同时游玩国服和国际服时，可双击 `一键启动-全服.bat`。全服入口会保留日服启动器，以免游戏一同退出。只玩国际服的玩家请访问[国际服仓库](https://github.com/ExpGiftia/azur-promilia-optimizer)。

### 日服 Foxo 屏幕翻译

以普通用户身份双击 `一键启动-全服.bat`，输入 **5**。优化步骤会单独请求 UAC。检测到日服游戏后会保留启动器，并从原来的普通用户窗口启动 Foxo。只想正常启动日服时选 **3**，再选 JP。

先安装 64 位 Python 3.12，并单独下载 [Foxo 源码](https://github.com/miaoyu2233/Foxo#readme)。在含有 `requirements.txt` 的 Foxo 根目录打开 PowerShell，执行以下命令。

~~~powershell
py -3.12 -m venv .venv312
.\.venv312\Scripts\python.exe -m pip install -r requirements.txt
[Environment]::SetEnvironmentVariable('AZUR_FOXO_HOME', (Get-Location).Path, 'User')
~~~

设置后重新打开 BAT。没有设置环境变量时，工具会查找优化器目录同级的 `work\Foxo`。在 Foxo 里选择「应用窗口翻译」，绑定 `AzurPromiliaJP` 窗口，设置日语转简体中文并选择翻译服务。使用联网翻译时，识别出的文字会发送给所选服务。
