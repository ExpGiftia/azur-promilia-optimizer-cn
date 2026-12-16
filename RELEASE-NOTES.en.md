## v2.2.7

[简体中文](RELEASE-NOTES.md) · **English**

If optimization fails, choosing to launch anyway now rolls back changes made during this attempt. The optimizer waits for the game process or, in compatibility mode, the launcher before reporting success.

The GUI now remembers the previous Game DVR capture preference across sessions. Restoring performance settings restores the saved value or removes the value if it was originally absent. A later manual change to a nonzero value is preserved. Settings changed before this version cannot be reconstructed.

For mainland China clients, launch the game manually and choose Optimize only.

## v2.2.6

[简体中文](RELEASE-NOTES.md) · **English**

Use **RAM disk** directly in the optimizer. **Cache management** combines cache migration and logon repair in the original four-column layout.

Start the mainland China client manually with its official launcher, then choose **Optimize only**. MirrorChyan updates remain available.

Text is rasterized at the current display DPI. The renderer was checked at every integer DPI from 96 to 480 in light and dark themes. A busy drive letter, damaged settings or a missing backup can now be handled before changing cache paths.

### RAM disk and cache management

Open **Maintenance → RAM disk → Check status**. Close the game and its launcher, including the tray icon. Choose a size from 1 to 8 GB and decide whether to rebuild at sign-in. These two settings apply to the next installation. Choose **Install and migrate**, check the confirmation and approve the Windows prompt.

The optimizer backs up the shader caches it finds for all installed regions, including shared paths. New files go to the RAM disk. The default is 1 GB, allocated dynamically. The first choice is R. If the preferred or saved drive letter is occupied by another volume, the optimizer randomly selects a free letter from D through Z and updates the links. If none is available, it stops. **Check status** shows the actual letter, links and scheduled tasks.

**Release disk, keep settings** restores the original folders. Use **Start RAM disk** to mount again. **Restore and uninstall** also removes the scheduled tasks and configuration. Automatic release after exit performs a full removal once both the game and launcher have closed. Temporary data disappears on release or restart. Keep personal files off this disk.

Before changing the cache location, release the disk. To upgrade tasks installed by the older standalone tool, restore and uninstall first, then install from the optimizer. Windows PowerShell 5.1 and ImDisk are required. If the driver is missing, installation requires internet access and administrator approval. If a request times out, check status and the activity log before retrying.

[Windows may report an untrusted publisher because the certificate is self-signed.](docs/SIGNING.en.md)
