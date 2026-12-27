# NBT Evo chimes for BMW CIC – USB installer v1.0

Replaces the 4 main CIC chimes (gongs) with the NBT Evo sounds, from a USB stick.
No menu, no coding, no E-Sys: plug in the stick and it installs by itself, with its own install screen.

![Install screen](docs/install-screen.png)

> **Download:** [NBT.Evo.Chimes.1.0.zip](https://github.com/dxdragos1/nbt-evo-chimes-cic/releases/download/v1.0/NBT.Evo.Chimes.1.0.zip): the complete stick package (scripts + sounds), ready to use.
> It is also attached in the SpoolStreet thread: https://www.spoolstreet.com/threads/11799/
> The `stick` folder of this repository holds the same files.

**Bug reports are very welcome!** If something doesn't work on your car, open an [Issue](../../issues) or reply in the forum thread, with your car model, CIC software version and the log files from the stick. I'm also looking forward to your reviews: tell me how it works on your car.

## Links
- Release thread on SpoolStreet: https://www.spoolstreet.com/threads/11799/
- My other CIC project, NBT style volume popup: https://www.spoolstreet.com/threads/cic-custom-volume-popup-nbt-style.11798/

## Features
- Replaces 4 sound files every CIC has, in `/mnt/EFS_RO/wave`, keeping the same names. Nothing else is added, deleted or changed.
- Install screen "NBT EVO CHIMES 1.0" with a progress bar.
- Backs up **your car's** original sounds to the stick before writing anything (`GONGS/BACKUP_CIC`).
- Every file is written as `.new`, compared, renamed and compared again. If something fails, the files already changed are put back.
- The flash is writable only while the 4 files are written, then read only again.
- Easy restore of the original sounds.

## Tested on
| Car | Head unit | Software |
|-----|-----------|----------|
| E90 | CIC Professional | K10185A |
| F10 | CIC High | M12051A |
| F30 | CIC | – |

If a CIC is missing one of the files or has no space on the flash, the installer stops with **FAILED** before writing anything.

## Install
1. Unzip the package and copy `copie_scr.sh`, `INSTALL` and `GONGS` to the root of a FAT32 USB stick.
2. Start the car and wait until the CIC is fully up.
3. Plug in the stick. The screen shows CHECKING → SAVING THE ORIGINAL SOUNDS → WRITING → **INSTALLED**.
4. Remove the stick and restart the CIC (hold the volume knob for ~25 s).

## Restore the original sounds
Put an empty file named `RESTORE.TXT` in the root of the stick and plug it in. Wait for **RESTORED**, then restart the CIC.
The originals come from `GONGS/BACKUP_CIC`, saved from your own CIC on the first install. **Keep that folder.**

## Not included in v1.0
The NBT Evo PDC (parking sensor) sounds. Your PDC beeps stay the CIC's original ones; they are planned for a future version.

## Logs
After a run, the stick has `INSTALL.TXT`, `GONG.TXT` and `SPLASH.TXT`. If something goes wrong, attach them to an [Issue](../../issues) or post them in the forum thread, together with your car and CIC software version.

## Repository layout
| Path | What it is |
|------|------------|
| `stick/copie_scr.sh` | Start script run by the CIC from the stick (encoded, as the CIC expects it) |
| `stick/INSTALL/gong.sh` | The installer: checks, backup, write, restore |
| `stick/INSTALL/splash` | The install screen (SH4 binary for the CIC) |
| `stick/GONGS/NEW` | The 4 NBT Evo sounds that get installed |
| `stick/GONGS/ORIGINALS_E90` | Stock CIC sounds, used by restore only if your own backup is missing |
| `source/copie_scr.plain.sh` | `copie_scr.sh` in plain text, to read what it does |
| `source/splash.c`, `FontGen.cs`, `build_splash.ps1` | Source and build script of the install screen |

## Disclaimer
Use at your own risk. This is not affiliated with or endorsed by BMW. "BMW", "CIC" and "NBT" are used only to describe what the software works with.

## License
Code: MIT, see [LICENSE](LICENSE). The sound files are BMW audio and are not covered by the MIT license.

Made by **dxdragos1**.
