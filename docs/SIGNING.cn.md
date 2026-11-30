# 自签名证书核验与信任

**Windows 默认仍会显示发行者不受信任。** 这是自签证书的信任限制。工具不会修改 Windows 的证书信任设置。

如果要让当前 Windows 用户信任此签名，请先核对证书 SHA-256，再按需手动导入。

在解压目录打开 PowerShell，运行以下命令。只有结果与文档中的 SHA-256 完全一致时才继续。

```powershell
Get-FileHash -LiteralPath '.\AzurPromilia-CodeSigning.cer' -Algorithm SHA256
```

**SHA-256** `281E42AD58BAC17DAD58DDD3B3B2CD06DCFF8AC18C953733686CC77A1021CE82`

仅在你决定信任该发行者时执行导入。它会把该证书加入当前用户的受信任根证书存储区。此信任适用于使用同一证书签署的其他文件。

```powershell
Import-Certificate -FilePath '.\AzurPromilia-CodeSigning.cer' -CertStoreLocation 'Cert:\CurrentUser\Root'
```

查看脚本签名状态。若组织策略仍拦截，请联系管理员。

```powershell
Get-AuthenticodeSignature -LiteralPath '.\tools\Menu.ps1' | Format-List Status, StatusMessage, SignerCertificate
```

如需撤销信任，可移除指纹精确匹配的证书。

```powershell
Remove-Item -LiteralPath 'Cert:\CurrentUser\Root\5363DEB7FEFA6A34F4354A020887521F16FCDF34'
```

[Microsoft PowerShell signing documentation](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_signing)
