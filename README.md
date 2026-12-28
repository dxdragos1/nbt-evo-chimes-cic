# NBT Evo chimes for BMW CIC – USB installer v1.0.1

Replaces the 4 main CIC chimes (gongs) with the NBT Evo sounds, from a USB stick.
No coding, no E-Sys: plug in the stick and pick **Install chimes** or **Original chimes** with the iDrive knob.

![Install screen](docs/install-screen.png)

> **Download:** [NBT.Evo.Chimes.1.0.1.zip](https://github.com/dxdragos1/nbt-evo-chimes-cic/releases/download/v1.0.1/NBT.Evo.Chimes.1.0.1.zip): the complete stick package (scripts + sounds), ready to use.
> It is also attached in the SpoolStreet thread: https://www.spoolstreet.com/threads/11799/
> The `stick` folder of this repository holds the same files.

**Bug reports are very welcome!** If something doesn't work on your car, open an [Issue](../../issues) or reply in the forum thread, with your car model, CIC software version and the log files from the stick. I'm also looking forward to your reviews: tell me how it works on your car.

## Links
- Release thread on SpoolStreet: https://www.spoolstreet.com/threads/11799/
- My other CIC project, NBT style volume popup: https://www.spoolstreet.com/threads/cic-custom-volume-popup-nbt-style.11798/

## Features
- Replaces 4 sound files every CIC has, in `/mnt/EFS_RO/wave`, keeping the same names. Nothing else is added, deleted or changed.
- Install menu on the CIC screen, driven with the iDrive knob: **Install chimes / Original chimes / Close**. If nothing is picked within 60 s, it installs.
- Backs up **your car's** original sounds before writing anything: to the stick (`GONGS/BACKUP_CIC`) and, when the CIC has its hard disk, to `/mnt/hbdebug/gng/backup`.
- Every file is written as `.new`, compared, renamed and compared again. If something fails, the files already changed are put back.
- The flash is writable only while the 4 files are written, then read only again.
- Updating from v1.0: just run v1.0.1, it recognises the v1.0 chimes.

## Tested on
| Car | Head unit | Software |
|-----|-----------|----------|
| E90 | CIC Professional | K10185A |
| F10 | CIC High | M12051A, HMI B1107-501-1123Q (v1.0.1 menu) |
| F30 | CIC | – |

If a CIC is missing one of the files or has no space on the flash, the installer stops with **FAILED** before writing anything.

## Install
1. Unzip the package and copy everything (`copie_scr.sh`, `INSTALL`, `INSTMENU`, `GONGS`) to the root of a FAT32 USB stick.
2. Start the car and wait until the CIC is fully up.
3. Plug in the stick. The menu shows up: choose **Install chimes** (or wait 60 s) and wait for the end.
4. Remove the stick and restart the CIC (hold the volume knob for ~25 s).

## Get the original sounds back
Plug in the stick and choose **Original chimes** in the menu, then restart the CIC.
Without the menu: put an empty file named `RESTORE.TXT` in the root of the stick and plug it in.
The originals come from your own backup (hard disk, then `GONGS/BACKUP_CIC` on the stick). **Keep that folder.**

## Not included yet
The NBT Evo PDC (parking sensor) sounds. Your PDC beeps stay the CIC's original ones.

## Changelog
- **v1.0.1**: install menu with the iDrive knob; backup also on the CIC's hard disk; 02_RevG and 13_CCG 4.5 dB quieter (about as loud as the originals); restore works when a sound is missing on the CIC; a `BACKUP_CIC` from another car is never used (moved to `GONGS/BACKUP_OTHER_CIC_n`). Thanks to everyone on SpoolStreet for testing and suggestions.
- **v1.0**: first release.

## Logs
After a run, the stick has `INSTALL.TXT`, `GONG.TXT` and `INSTMENU.TXT` (`SPLASH.TXT` when the screen without menu is used). If something goes wrong, attach them to an [Issue](../../issues) or post them in the forum thread, together with your car and CIC software version.

## Repository layout
| Path | What it is |
|------|------------|
| `stick/copie_scr.sh` | Start script run by the CIC from the stick (encoded, as the CIC expects it) |
| `stick/INSTALL/gong.sh` | The installer: checks, backup, write, restore |
| `stick/INSTALL/splash` | The install screen without menu (SH4 binary for the CIC) |
| `stick/INSTMENU/instmenu` | The install menu (SH4 binary for the CIC, see Third-party below) |
| `stick/GONGS/NEW` | The 4 NBT Evo sounds that get installed |
| `stick/GONGS/PREV_1.0` | The two louder v1.0 sounds, so v1.0.1 recognises an earlier install |
| `stick/GONGS/ORIGINALS_E90` | Stock CIC sounds, used by restore only if your own backup is missing |
| `source/copie_scr.plain.sh` | `copie_scr.sh` in plain text, to read what it does |
| `source/splash.c`, `FontGen.cs`, `build_splash.ps1` | Source and build script of the install screen |

## Disclaimer
Use at your own risk. This is not affiliated with or endorsed by BMW. "BMW", "CIC" and "NBT" are used only to describe what the software works with.

## License
Code: MIT, see [LICENSE](LICENSE). The sound files are BMW audio and are not covered by the MIT license.

### Third-party
`stick/INSTMENU/instmenu` is based on the install menu of the CarPlay stick and is **not** covered by the MIT license: it is licensed under the PolyForm Noncommercial License 1.0.0 (https://polyformproject.org/licenses/noncommercial/1.0.0).

Required Notice: Copyright (c) 2026 josemalm32 (https://github.com/josemalm32)
Required Notice: Install menu by jmalm and scrypt_tokens

Made by **dxdragos1**.
