# Verify and trust the self-signed certificate

**Windows may still report an untrusted publisher by default.** This is a trust limitation of self-signed certificates. The tool does not change Windows certificate trust settings.

To trust the signature for your Windows user account, verify the certificate’s SHA-256 hash before importing it manually.

Open PowerShell in the extracted folder. Continue only if the SHA-256 matches the expected value exactly.

```powershell
Get-FileHash -LiteralPath '.\AzurPromilia-CodeSigning.cer' -Algorithm SHA256
```

**SHA-256** `281E42AD58BAC17DAD58DDD3B3B2CD06DCFF8AC18C953733686CC77A1021CE82`

Import the certificate only if you choose to trust this publisher. This adds the certificate to your current user’s trusted root store and also affects other files signed with the same certificate.

```powershell
Import-Certificate -FilePath '.\AzurPromilia-CodeSigning.cer' -CertStoreLocation 'Cert:\CurrentUser\Root'
```

Check the script signature. If organizational policy still blocks execution, contact your administrator.

```powershell
Get-AuthenticodeSignature -LiteralPath '.\tools\Menu.ps1' | Format-List Status, StatusMessage, SignerCertificate
```

To revoke the trust you added, remove the certificate with this exact thumbprint.

```powershell
Remove-Item -LiteralPath 'Cert:\CurrentUser\Root\5363DEB7FEFA6A34F4354A020887521F16FCDF34'
```

[Microsoft PowerShell signing documentation](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_signing)
