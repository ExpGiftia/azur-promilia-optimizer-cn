> **Windows may show an untrusted publisher by default.** This release uses a self-signed certificate and does not change Windows trust settings. Verify the certificate before importing it manually. [Certificate instructions](docs/SIGNING.en.md)

[简体中文](RELEASE-NOTES.md) · [English](RELEASE-NOTES.en.md)

## What changed

The CN GUI beta `v1.2.2-beta.1` adds game and installation-drive counters to the performance CSV. Select your installation and choose **Record metrics** to start a recording.

- `GamePID` and `GameAge_s` identify the selected process and its age in seconds. System sampling continues when the game exits and picks up a new process when you restart the same installation.
- `GameWorkingSet_MiB` and `GamePrivateCommit_MiB` show the working set and private committed memory. Options now offers 360- and 480-minute recordings for longer comparisons.
- `GameRead_MiBps` and `GameReadOps_per_s` measure process I/O. `DriveReads_per_s` and `DriveAvgRead_ms` cover the whole installation drive, including reads by other programs. For combat stutter, select a one-second interval and note the time to compare against the CSV.
- Unavailable readings stay blank. Read rates start after two valid samples and reset when the game restarts. A separate optimizer window can run maintenance during a recording.

Second-level sampling can miss a single-frame hitch. A rising memory trace alone does not establish a leak.

## Quick start

Save the test executable in a writable folder and run it. The default language is Simplified Chinese. You can select English in Options. [Download Optimizer.exe](https://github.com/ExpGiftia/azur-promilia-optimizer-cn/raw/refs/tags/v1.2.2-beta.1/bin/Optimizer.exe)
