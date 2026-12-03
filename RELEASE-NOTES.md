## v2.2.0

「设置 → 软件更新」现在集中提供版本检查、Mirror 酱 CDK 和 GitHub 下载入口。

> **Windows 默认可能显示发行者不受信任。** 这是自签名证书的信任限制，工具不会修改 Windows 信任设置。请先核对证书 SHA-256，再按需手动导入。 [自签名证书说明](docs/SIGNING.cn.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## 本版变化

- 检查版本无需 CDK。使用 Mirror 酱下载时，请填写自己的 CDK。Windows 会为当前用户加密保存，留空保存即可清除。
- 下载前可查看版本说明。工具会核对 ZIP、签名清单和文件，再将新版放入新目录。如果目录已存在，可以另选位置；遇到超时可以重试或打开 GitHub 下载。
- 「屏幕翻译」的安装向导现指向 Foxo 正式版。带 Foxo 的完整包已包含 v0.4.0、日中词库和两款日文 OCR 模型。

## 快速开始

下载本语言的 ZIP，完整解压到可写入的目录，运行 `Optimizer.exe`。遇到问题可在「运行日志」右上角展开菜单导出日志。反馈时请附区服、操作步骤和错误码，并先检查日志中的个人路径。

[使用说明 · v2.0.0](docs/GUI-v2.0.0.md)

[前往 Mirror 酱下载国服版](https://mirrorchyan.com/zh/projects?rid=azur-promilia-optimizer-cn)
