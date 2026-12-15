# RAM cache backend

[简体中文](../../RELEASE-NOTES.md) · [English](../../RELEASE-NOTES.en.md)

The native optimizer embeds the backend and RamDyn as resources 212 and 213. It uses Windows PowerShell 5.1 without a second manager window. Installation creates a persistent worker under `%ProgramData%\AzurPromiliaRamCache\<SID>` for the scheduled tasks. Existing installations retain their current worker until reinstalled. Avoid running a legacy tool at the same time.

Run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File gui\ram\tests\Smoke.ps1` from the repository root. For a read-only check of a built executable run `Optimizer.exe --ram-cache-smoke` and check for exit code zero.

The optional elevated `Live.ps1` test needs ImDisk and an occupied ordinary D drive. It uses an isolated cache fixture and two temporary mounts on randomly selected free letters. It does not register tasks.

Based on [Azur Promilia RAM Cache v2.1.0](https://github.com/ExpGiftia/azur-promilia-ram-cache/tree/c6a650f), adapted for the optimizer. See [third-party components](THIRD-PARTY.md), [license notices](THIRD-PARTY-LICENSES.txt), [code license](LICENSE) and [documentation license](LICENSE-CC-BY-SA-4.0.txt).
