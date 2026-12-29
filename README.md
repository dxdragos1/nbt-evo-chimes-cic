# Chime styles for BMW CIC – USB installer v1.1.0, based on NBT Evo chimes v1.0.1

Replaces the 4 main CIC chimes (gongs) with those of a newer BMW, BMW i, MINI or Rolls-Royce, from a USB stick.
No coding, no E-Sys: plug in the stick and pick a style, or **Original chimes**, with the iDrive knob.

![Menu](docs/chime-menu.png)

> This is KClemente's modified fork of [dxdragos1/nbt-evo-chimes-cic](https://github.com/dxdragos1/nbt-evo-chimes-cic).
> **v1.1.0 has been tested on a CIC and works.**
> **Download:** `CIC.Chime.Styles.1.1.0.zip` on the [Releases](../../releases) page, the complete stick package.
> The `stick` folder of this repository holds the same sounds and scripts. The original release is on the
> [upstream page](https://github.com/dxdragos1/nbt-evo-chimes-cic/releases) and in the
> [SpoolStreet thread](https://www.spoolstreet.com/threads/11799/).

Please report problems with this fork [here](../../issues), not to dxdragos1, with your car model, CIC software version and the log files from the stick.

## Links
- Original release thread on SpoolStreet: https://www.spoolstreet.com/threads/11799/
- dxdragos1's other CIC project, NBT style volume popup: https://www.spoolstreet.com/threads/cic-custom-volume-popup-nbt-style.11798/

## Features
- Replaces 4 sound files every CIC has, in `/mnt/EFS_RO/wave`, keeping the same names. Nothing else is added, deleted or changed.
- Install menu on the CIC screen, driven with the iDrive knob: **BMW / BMW i / MINI / Rolls-Royce / Original chimes / Close**. If nothing is picked within 59 s, it closes and changes nothing.
- Backs up **your car's** original sounds before writing anything: to the stick (`GONGS/BACKUP_CIC`) and, when the CIC has its hard disk, to `/mnt/hbdebug/gng/backup`. A backup on the hard disk is never overwritten.
- Every file is written as `.new`, compared, renamed and compared again. If something fails, the files already changed are put back.
- The flash is writable only while the 4 files are written, then read only again.
- Updating from v1.0 or v1.0.1: just run it, it recognises their chimes.

## Tested on
**v1.1.0** (this fork): tested on a CIC and verified as working.

Results of the original v1.0 / v1.0.1 by dxdragos1:

| Car | Head unit | Software |
|-----|-----------|----------|
| E90 | CIC Professional | K10185A |
| F10 | CIC High | M12051A, HMI B1107-501-1123Q (v1.0.1 menu) |
| F30 | CIC | – |

If a CIC is missing one of the files or has no space on the flash, the installer stops with **FAILED** before writing anything.

## Install
1. Unzip the package and copy everything (`copie_scr.sh`, `INSTALL`, `INSTMENU`, `GONGS`) to the root of a FAT32 USB stick.
2. Start the car and wait until the CIC is fully up.
3. Plug in the stick. The menu shows up: choose a style and wait for the end.
4. Remove the stick and restart the CIC (hold the volume knob for ~25 s).
5. After the first install, copy `GONGS/BACKUP_CIC` from the stick to your PC.

Without the menu: put a file `CHIMES.TXT` in the root of the stick with `BMW`, `BMW i`, `MINI` or `Rolls-Royce` in the first line.

## Get the original sounds back
Plug in the stick and choose **Original chimes** in the menu, then restart the CIC.
Without the menu: put an empty file named `RESTORE.TXT` in the root of the stick and plug it in.
The originals come from your own backup (hard disk, then `GONGS/BACKUP_CIC` on the stick). **Keep that folder.**

## Sounds
The styles are G-series sounds (group `FF000000`), converted to 22050 Hz mono 16 bit and brought as close to the loudness of the stock CIC file as possible without clipping (most are 1 to 5 dB quieter).

| CIC file | G-series ID | Sound |
|----------|-------------|-------|
| `13_CCG_22050_Lo.wav` | 09 | CCG |
| `02_RevG_22050_3x_Lo.wav` | 14 | Reverse |
| `11_DG_22050_Lo.wav` | 03 | DG |
| `04_IMG_22050_3x_Lo.wav` | 10 | IMG |

The original v1.0.1 pairs them differently (IMG/Reverse on `13_CCG`, CCG on `11_DG` and `04_IMG`), so its chimes differ from the BMW style.

## Not included yet
The NBT Evo PDC (parking sensor) sounds. Your PDC beeps stay the CIC's original ones.

## Changelog
- **v1.1.0** (fork by KClemente, 2026.12.28): the BMW chimes are made from the original sound files, those of v1.0.1 sound like recordings; choice of 4 chime styles in the menu or with `CHIMES.TXT`; no choice now changes nothing; the backup of the original sounds is no longer overwritten when the sounds on the stick are changed between two installs; `.gitattributes` keeps the scripts in LF, a Windows checkout made `gong.sh` unusable on the CIC.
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
| `stick/GONGS/SETS` | The sounds that get installed: `BMW`, `BMWI`, `MINI`, `RR` |
| `stick/GONGS/NEW` | The v1.0.1 sounds (recordings): not installed, only used to recognise them on the CIC |
| `stick/GONGS/PREV_1.0` | The two louder v1.0 sounds, also only used to recognise them |
| `stick/GONGS/ORIGINALS_E90` | Stock CIC sounds, used by restore only if your own backup is missing |
| `source/copie_scr.plain.sh` | `copie_scr.sh` in plain text, to read what it does |
| `source/encode_copie_scr.py` | Encodes it to `stick/copie_scr.sh` |
| `source/patch_menu.py` | Makes `stick/INSTMENU/instmenu` from the v1.0.1 one: edit the entries and credits here |
| `source/make_sets.py` | Makes `stick/GONGS/SETS` from the extracted G-series sounds |
| `source/splash.c`, `FontGen.cs`, `build_splash.ps1` | Source and build script of the install screen |

## Disclaimer
Use at your own risk. This is not affiliated with or endorsed by BMW. "BMW", "CIC" and "NBT" are used only to describe what the software works with.

## License
Code: MIT, see [LICENSE](LICENSE). The sound files are BMW audio and are not covered by the MIT license.

### Third-party
`stick/INSTMENU/instmenu` is based on the install menu of the CarPlay stick, was modified for this fork with `source/patch_menu.py`, is **not** covered by the MIT license: it is licensed under the PolyForm Noncommercial License 1.0.0 (https://polyformproject.org/licenses/noncommercial/1.0.0).

Required Notice: Copyright (c) 2026 josemalm32 (https://github.com/josemalm32)
Required Notice: Install menu by jmalm and scrypt_tokens

Made by **dxdragos1**. Chime styles by **KClemente**.
