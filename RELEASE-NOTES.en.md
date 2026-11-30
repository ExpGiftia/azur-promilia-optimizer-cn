# Azur Promilia CN-Server Optimizer

> **Windows may still report an untrusted publisher by default.** This is a trust limitation of self-signed certificates. The tool does not change Windows certificate trust settings.
>
> To trust the signature for your Windows user account, verify the certificate’s SHA-256 hash before importing it manually. [Verify and trust the self-signed certificate](docs/SIGNING.en.md)

[![简体中文](https://img.shields.io/badge/Language-简体中文-b07219)](RELEASE-NOTES.md) [![English](https://img.shields.io/badge/Language-English-2ea44f)](RELEASE-NOTES.en.md)

A Windows PC toolkit for shader cache cleanup, cache relocation, and performance tuning.

## What's new

- Separate BAT launchers for the CN-only tools and the all-server mode menu.
- When an interactive cleanup or optimization finishes, the mode menu opens again. Enter **0** to leave the current menu.
- A dedicated restore launcher restores the saved power plan and resets running game processes to Normal priority.
- The restore menu offers three choices: restore everything (the default), restore performance settings only, or restore the cache location only. Cache restoration requires typing YES and keeps existing data on the destination drive.

## Quick start

Extract the entire ZIP, then double-click the launcher you need.

| File | Use |
|---|---|
| 一键启动.bat | Open the CN tools menu. Choose **1** to select a mode. |
| 一键启动-全服.bat | Open the all-server mode menu. Choose a server when launching the game. |
| 一键还原.bat | Restore the power plan and game process priority. |

## Server support

The CN launcher targets mainland China. The all-server launcher detects CN, JP, KR, and TW clients. The KR client has yet to be tested on a live installation.

Once the game window is ready, the optimizer attempts to close the verified CN launcher. The all-server entry keeps the JP launcher running to prevent the game from exiting with it.

## Notes

- Requires Windows 10 or 11 and Windows PowerShell 5.1.
- See the [English README](README.en.md) for separate steps to manage scheduled tasks, cache junctions, and Defender exclusions.
- [Code: PolyForm Noncommercial 1.0.0](LICENSE-PolyForm-Noncommercial-1.0.0.md) · [Docs: CC BY-SA 4.0](LICENSE)
