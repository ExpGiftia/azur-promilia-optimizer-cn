> [!IMPORTANT]
> **v2.3.1 LTSC · 官方启动器或直接启动**
>
> 点击「优化并启动游戏」后，默认打开官方启动器。关闭兼容模式后可直接启动游戏。内存盘计划任务由内置的 `RamTask.exe` 在后台运行，无需单独下载或启动。
>
> 完整解压 ZIP，保留同目录的 `Optimizer.exe`、`SHA256SUMS.txt` 和 `SHA256SUMS.txt.p7s`。启动时离线验证清单签名和程序本体。自检失败时，请重新下载官方完整包并解压到新目录，保留上一版用于回退。

<div align="center">

<img src="docs/assets/project-logo.png" width="144" height="144" alt="Azur Promilia Optimizer" />

# 蓝色星原：旅谣 国服优化工具（PC）

在 Windows 上为国服游戏应用性能设置，管理着色器缓存，记录 CPU、内存和显卡占用，方便排查卡顿。

<a href="https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/latest">下载</a> · <a href="#快速开始">快速开始</a>

<strong>简体中文</strong> · <a href="./README.en.md" lang="en">English</a>

<a href="./LICENSE-PolyForm-Noncommercial-1.0.0.md">代码 · PolyForm Noncommercial 1.0.0</a> &nbsp;|&nbsp; <a href="./LICENSE">文档 · CC BY-SA 4.0</a>

</div>

### [Windows x64 v2.3.1 LTSC · 正式版](./RELEASE-NOTES.md) · [GitHub](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.3.1) · [SHA-256](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/SHA256SUMS.txt)

[en ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-en.zip) · [zh-CN ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-zh-CN.zip)

单独下载 Foxo v0.7.2 · [完整便携包](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip) · [更新程序](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo.exe)

### 快速开始

1. 下载[简体中文 ZIP](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.3.1/AzurPromilia-CN-Optimizer-GUI-v2.3.1-zh-CN.zip)，将全部文件解压到有写入权限的新文件夹，双击 `Optimizer.exe`。
2. 首次运行时，在左侧选择「快速开始」，按提示完成新手教程。中途退出后，下次打开时会继续显示教程。之后可从「设置 → 新手教程」重看。
3. 在「游戏客户端」中选择国服客户端，点击「优化并启动游戏」，然后在官方启动器中点击「开始游戏」。

**直接启动游戏**

启动前，在「设置」中取消勾选「兼容模式（使用官方启动器）」。等待 15 秒后确认，再点击「优化并启动游戏」。如果登录或更新需要官方启动器，请重新勾选此选项。直接启动仅通过模拟客户端测试。

如果游戏已经在运行，点击「性能优化」即可应用设置，无需重启游戏。

**画质与高级设置**

请在游戏内手动调整画质。建议先选择「极高」，将帧率上限设为 120 FPS，关闭垂直同步和 DLSS，选择 FSR。

选择「高级设置」会先弹出确认框。默认按钮为「返回」。点击「继续」后，需依次确认两次，每次等待 3 秒。随后可逐项查看画质、缓存迁移、内存盘、性能记录和还原说明。

材质选「极高」，模型至少选「高」，关闭体积雾。低配求稳可选 60 FPS。若游戏内不限制帧率，建议在显卡控制面板按显示器刷新率限帧。FSR 可将 1280 × 720 的画面重建到 1920 × 1080，实际渲染分辨率取决于档位。其余特效可自行调整。

**内存盘**

操作前请先退出游戏和启动器。创建、手动启动和登录重建前，工具会检查缓存路径。识别到已迁移的链接时，先将路径还原为当前用户 `%TEMP%` 下的普通目录，停用对应的旧迁移自愈任务，保留迁移盘原文件。遇到备份冲突或无法确认的链接时停止。旧版已安装内存盘的用户，请先用旧版还原，再用新版重新创建，以更新登录时使用的后台组件。

### [Windows x64 v2.2.7](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.7) · [SHA-256](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/SHA256SUMS.txt)

| 界面语言 | 仅优化器 | 完整包 · Optimizer + Foxo v0.6.2 |
| --- | --- | --- |
| 简体中文 | [GUI · zh-CN](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Windows-x64-v2.2.7-zh-CN.zip) | [Full · zh-CN](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Optimizer-Foxo-Full-v2.2.7-zh-CN.zip) |
| English | [GUI · en](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Windows-x64-v2.2.7-en.zip) | [Full · en](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/download/v2.2.7/AzurPromilia-CN-Optimizer-Foxo-Full-v2.2.7-en.zip) |

任选一个 ZIP 解压到新目录，运行 `Optimizer.exe`。完整包内含 Foxo v0.6.2，支持日文转简体中文。点击「屏幕翻译」或运行 `Foxo/Foxo.exe` 即可使用。两种包均不含 BAT 脚本。

单独下载 Foxo v0.6.2 · [完整便携包](https://github.com/ExpGiftia/Foxo/releases/download/v0.6.2/Foxo-OCR-JP-win-x64-v0.6.2.zip) · [更新程序](https://github.com/ExpGiftia/Foxo/releases/download/v0.6.2/Foxo.exe)

[v2.2.7](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.7) · 历史版本，国服需手动启动。

**项目介绍视频 (YouTube)** · [中文](https://youtube.com/watch?v=0kyk1XeCL9o&feature=youtu.be) · [English](https://www.youtube.com/watch?v=WTBhEeQLDuM) · [日本語](https://www.youtube.com/watch?v=DDmrg0ne4tQ)

> **Windows 默认仍会显示发行者不受信任。** 这是自签证书的信任限制。工具不会修改 Windows 的证书信任设置。
>
> 如果要让当前 Windows 用户信任此签名，请先核对证书 SHA-256，再按需手动导入。 [自签名证书核验与信任](docs/SIGNING.cn.md)

本分支的图形界面使用 C 编写，可在 Windows 上独立运行。安装 Visual Studio 2022 的“使用 C++ 的桌面开发”工作负载和 Windows SDK 后，可用下方命令编译，再打开 `Optimizer.exe`。点击客户端卡片切换安装位置，在“设置”里调整语言和记录时长。清理只处理当前着色器缓存目录里的 `.spcb` 文件，保留 RAM 缓存备份。

    .\gui\Build.ps1 -Language zh-CN

界面、菜单、弹窗和日志内嵌思源黑体。正文为 400，强调文字为 600，标题为 700。字体可免费商用，无需安装。 [字体许可证](LICENSE-Source-Han-Sans.txt)

此分支的 GUI 优先用 GPU 绘制界面。显卡不可用或渲染中断时，会自动切换到软件渲染，当前操作可以继续。运行日志会显示实际使用的显卡或回退错误码。

在「运行日志」右上角点击小箭头，选择「导出日志」。资源管理器会打开保存目录。操作失败时也会自动保存日志。提交 GitHub Issue 时，请写明服务器、复现步骤、预期和实际结果，检查日志里的个人路径后再附上文件。

图形界面的国服、日服、韩服和台服均支持两种启动方式。兼容模式下日服固定保留启动器。

**[国服历史 GUI · v2.0.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.0.0)** · [历史版使用说明](docs/GUI-v2.0.0.md)

带有 Mirror酱更新功能的构建可在「设置 → 软件更新 → 检查更新」查看当前通道的新版本。下载语言跟随安装包。检查版本无需 CDK。使用国内镜像下载前，在同一菜单打开 MirrorChyan CDK，填写自己的 CDK。Windows 按当前账户加密保存 CDK，安装新版后可以继续使用。留空保存会保留原值，需要删除时点「清除已保存的 CDK」。也可选择 GitHub Releases。镜像更新在当前安装目录内解压，校验完整 ZIP 和签名文件清单后，只替换有变化的发行文件。更新完成后可立即重启；遇到文件冲突时会提示并保留本地改动。

[正式版脚本 v1.1.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.1.0)

<details>
<summary>查看全部版本（按版本号从高到低）</summary>

| 版本 | 发布方式 |
| --- | --- |
| [v2.2.7](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.7) | GUI 正式版 |
| [v2.2.6](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.6) | GUI 正式版 |
| [v2.2.5](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.5) | GUI 正式版 |
| [v2.2.4](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.4) | GUI 正式版 |
| [v2.2.3](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.3) | GUI 正式版 |
| [v2.2.2](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.2) | GUI 正式版 |
| [v2.2.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.1) | GUI 正式版 |
| [v2.2.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.2.0) | GUI 正式版 |
| [v2.1.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.1.0) | GUI 正式版 |
| [v2.0.0](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.0.0) | GUI 正式版 |
| [v2.0.0-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v2.0.0-beta.1) | GUI 预发布版 |
| [v1.3.0-beta.1](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/v1.3.0-beta.1) | GUI 预发布版 |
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

排查战斗卡顿时，选中国服客户端，在「设置」里选 1 秒采样，再点「性能监控」。长时间游玩可选择 360 或 480 分钟，比较同一场景在刚启动、长时间游玩和重启后的读数。

一键解决《蓝色星原：旅谣》**国服** PC 端最常被反馈的两个问题：

1. **系统盘被着色器缓存无限塞满**：每次启动游戏都会把约 **450 MB** 的 `ShaderProgramCodeCache` 重新写进 `%TEMP%\manjuu`，而且不会清理旧文件。玩上几天就可能浪费数 GB 空间，还白白消耗 SSD 写入寿命。
   - 参考视频：[你的C盘正在被蓝色星原无限塞屎（Bilibili）](https://www.bilibili.com/video/BV1C714zyEs7/)
2. **卡顿**：瓶颈**不是显卡**，而是 CPU 单线程 + 内存 + 引擎本身。启动器在后台抢 CPU/内存、DLSS 有 bug、游戏越玩越卡（内存泄漏）。
   - 参考视频：[技术分析：性能问题究竟因何而起？](https://www.bilibili.com/video/BV1xv1Nz9Ewf)、[为什么关掉游戏启动器，游戏能够变流畅？](https://www.bilibili.com/video/BV1js11zXEBd)

## 用 Foxo 进行屏幕翻译

主界面的「屏幕翻译」会打开已配置的 Foxo。要使用 v0.7.2，请单独下载新版并选择其目录。

1. 已安装 Foxo v0.7.2 可跳过此步。请将 [Foxo 便携包](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip) 解压到可写目录。
2. 便携版已包含日中词库和两款日文 OCR 模型。
3. 点击「屏幕翻译」。首次提示安装时，点「选择目录并启动」，选中包含 `Foxo.exe` 的目录。以后点击按钮即可直接启动。移动程序后，可在「设置」里的「Foxo 安装与位置」重新选择。

在 Foxo 中点击「应用窗口翻译」，再选择游戏窗口。默认情况下，词库未命中的识别文字会发送给 MyMemory。

### Foxo 常见问题

**应该下载哪个包？**

已有 Foxo 或不需要翻译时，选仅含优化器的 ZIP。首次使用翻译时，选 Full 完整包，解压后保留整个 `Foxo/` 目录。

**点击「屏幕翻译」没有反应，或打开了旧版怎么办？**

先直接运行完整包里的 `Foxo/Foxo.exe`。如果能启动，在优化器「设置 → Foxo 安装与位置」重新选择包含 `Foxo.exe` 的目录。文件缺失时，核对 ZIP 的 SHA-256，再完整解压到新目录。

**如何单独更新 Foxo？**

在 Foxo「设置 → 软件更新」检查更新。手动升级正式版时，先退出 Foxo，再用上方的独立程序替换原目录中的 `Foxo.exe`，保留配置、词库和模型。

**模型加载失败或识别不到文字怎么办？**

确认 `Foxo.exe` 同级的 `models/ocr/` 中有模型文件。缺失时重新解压完整包。若模型已加载，请重新选择游戏窗口，用清晰的日文菜单测试，并在 Foxo「设置 → 性能」切换两款日文模型对比。

## 服务器支持

本项目**以国服为主**（Manjuu 直营，客户端 `AzurPromilia.exe` / `launcher.exe`，缓存目录 `%TEMP%\manjuu`，旧版本 `%TEMP%\manju` 同样兼容），已在真实国服安装上完成实测（缓存目录、进程名、启动器行为均验证）。

## 安全性（重要）

游戏内置内核级反作弊 **腾讯 ACE**。本工具集只做**系统级、可回滚**的操作：

- 切换电源计划（高性能）
- 调整游戏进程优先级（Windows 标准 API）
- 尝试关闭当前用户的 Game DVR 后台捕获设置
- 添加 Windows Defender 排除项（避免实时扫描拖慢每次 450 MB 的缓存重写）
- 删除 / 迁移着色器缓存目录（游戏会自行重建）

**本工具不注入代码，也不修改游戏文件、内存、网络封包或存档。** 为避免触发腾讯 ACE，请勿在运行《蓝色星原：旅谣》的电脑上使用 **OptiScaler**、**ReShade** 等注入类工具。

## 旧版 PowerShell 脚本

以下说明适用于仓库中的 BAT 和 PowerShell 脚本。v2.3.1 的 GUI 压缩包不含 BAT 文件，请按[快速开始](#快速开始)运行 `Optimizer.exe`。

### 目录结构

```text
一键启动.bat
一键还原.bat
tools/
docs/
```

### 使用脚本菜单

在脚本目录中双击 `一键启动.bat`，在工具列表中选择 **1** 进入模式菜单。操作完成后会回到模式菜单，输入 **0** 可返回工具列表。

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
[4] 仅应用优化（切电源计划，不启动游戏）
[0] 退出
```

国服旧参数 `-Mode 3` 会提示并退出。选择模式 4 只应用性能设置。

工具写入后会读回当前用户的 Game DVR 捕获设置，确认其值为 0。检查结果不会确认正在进行的录制是否已停止。

也可以带参数直接执行：

```powershell
.\一键启动.bat -Mode 1 -DryRun  # 只预览清理量
.\一键启动.bat -DetectOnly      # 只打印检测结果
```

| 参数 | 说明 |
|---|---|
| `-Mode 1/4/0` | 跳过菜单直接执行对应模式 |
| `-DryRun` | 清理只预览、不删除 |
| `-ShutdownWsl` | 顺带关闭 WSL2 释放内存 |

## 独立清理脚本

只想单独清理缓存（不动性能设置、不启动游戏）：

```powershell
.\一键启动.bat 清理缓存          # 清理
.\一键启动.bat 清理缓存 -DryRun  # 预览
```

它会**自动检测**：缓存目录（`%TEMP%\manjuu` / `%TEMP%\manju`）、游戏/启动器是否在运行、以及已安装客户端位置（注册表 + 磁盘扫描，仅供显示）。**没有任何写死的路径。** 删除缓存是安全的：游戏会重新生成，不影响账号和存档。若缓存已迁移到别的盘（是目录联接），清理只清空内容、**保留联接**。

## 各脚本一览

游戏运行时双击 `性能监控.bat`，默认采样 5 分钟，CSV 写入工具所在目录。

| 脚本 | 用途 | 何时运行 |
|---|---|---|
| 一键启动 | 选择清理缓存或应用性能设置 | 每次玩游戏 |
| 清理缓存 | 只清缓存 | 需要腾空间时 |
| 性能优化 | 只做优化（不启动游戏） | 游戏已在运行 / 已手动启动时 |
| 性能恢复 | 还原电源计划与优先级 | 玩完之后 |
| 系统设置 | Defender 排除 + 尝试关闭 Game DVR 捕获设置 | 一次性（管理员） |
| 性能诊断 | 采样 CPU/内存/GPU | 卡顿排查时 |
| 缓存监控 | 统计每次启动的写入量 | 想量化问题时 |
| 迁移缓存到其他盘 | 缓存搬到别的盘 | 一次性 / 联接丢失后 |
| 登录自愈 | 登录自动重建联接 | 一次性安装 |

## 游戏内设置建议（最重要）

- 将材质质量设为「高」或以上。
- **关掉 DLSS**（这游戏的 DLSS 会掉帧、间歇卡顿），改用 FSR 或原生 + TAA；
- 关闭自适应/动态分辨率；
- 帧率上限锁到显示器刷新率；游戏内垂直同步关掉、改用驱动/G-Sync；
- 越玩越卡 = 内存泄漏，**整个游戏大退重进**最有效。

## 系统要求

- Windows 10 / 11（64 位）
- Windows PowerShell 5.1（系统自带）
- 脚本为 **UTF-8 with BOM** 编码，PowerShell 5.1 直接运行不会乱码
- **Windows 11 说明**：完全支持。现代待机（S0）笔记本可能没有「高性能」电源计划——脚本会自动改用「卓越性能」或创建该计划（需管理员）；若仍失败，请到 设置 > 系统 > 电源 把电源模式设为「最佳性能」。
- 模式 3 和等待游戏的独立性能优化会按需请求管理员权限。仅清理、仅查看检测结果和仅切换电源计划不会主动提权。

## 还原性能设置和缓存位置

退出游戏和启动器后双击 `一键还原.bat`。

- **1** 全部还原（默认，直接按 Enter）
- **2** 只还原电源计划和游戏进程优先级
- **3** 只恢复缓存位置
- **0** 退出

恢复缓存位置时，先核对列出的目录联接和登录自愈任务，再输入 `YES`。迁移盘上的已有缓存会保留。若要另行移除 Defender 排除项，请以管理员身份执行 `.\一键启动.bat 系统设置 -Remove`。

## 常见问题

**Q：清缓存会不会让加载变慢？**

不会——这游戏每次启动本来就会重写整份缓存（这就是那个 bug）。想保留缓存就用菜单模式 4。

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

国服 GUI（`Optimizer.exe`）启动时会扫描国服、日服、台服和韩服。检测到多个客户端时，请在「游戏客户端」里选择要启动的区服。自定义安装目录也可在此手动指定。在兼容模式下选择日服后，「保留启动器」会自动开启并锁定。

缓存预览、清理和迁移默认覆盖全服，可在「游戏客户端」里切回「仅国服」。如果国服和台服共用同一缓存目录，清理会同时影响两者。还原缓存位置会检查所有区服已迁移的目录。

同时游玩国服和国际服时，可双击 `一键启动-全服.bat`。全服入口在兼容模式下会保留日服启动器，以免游戏一同退出。只玩国际服的玩家请访问[国际服仓库](https://github.com/ExpGiftia/azur-promilia-optimizer)。

### 全服 BAT 的 Foxo 源码版联动

全服入口的 **[5]** 会在启动日服并应用性能优化后尝试启动 Foxo。Foxo 需要单独安装，首次使用时在 Foxo 选择「应用窗口翻译」并绑定游戏窗口。游戏建议使用无边框窗口模式，避免其他窗口遮挡游戏画面。

请按 [Foxo 安装指南](https://github.com/ExpGiftia/Foxo#readme) 下载项目，在 Foxo 根目录运行：

```powershell
py -3.12 -m venv .venv312
.\.venv312\Scripts\python.exe -m pip install -r requirements.txt
```

可在 PowerShell 中执行 `[Environment]::SetEnvironmentVariable("AZUR_FOXO_HOME", "Foxo 的实际目录", "User")`，然后重新打开优化器。未设置时，工具会查找优化器目录同级的 `work\Foxo`。选项 5 会检查 Python 3.12 和部分核心依赖，失败时显示提示并返回模式菜单。普通启动选项无需 Foxo。

在 Foxo 设置日语转简体中文并选择翻译服务。联网服务会接收识别出的文字，服务限制及隐私政策请查看相应提供方。游戏实际画面的识别效果、译文位置与延迟仍需在本机确认。

## 日服屏幕翻译

[下载 Foxo v0.7.2 完整便携包（Windows x64）](https://github.com/ExpGiftia/Foxo/releases/download/v0.7.2/Foxo-OCR-JP-win-x64-v0.7.2.zip)，将日服游戏界面翻译为简体中文。解压后运行 `Foxo.exe`，选择「应用窗口翻译」并绑定游戏窗口。便携包内含两款日文 OCR 模型和中日对照词库，词库将日文原文与简体中文译文逐条配对。
