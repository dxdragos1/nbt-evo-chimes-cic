# BMW Chimes V2.5 for BMW CIC – USB installer

(formerly NBT Evo chimes for CIC)

Install once from a USB stick, then pick the chimes in the CIC itself: **Settings > Chimes**. The full install also adds the **G-series PDC (parking sensor) sounds**.
No coding, no E-Sys.

<img src="docs/chime-set-menu.png" width="380" alt="Settings > Chimes: chime set">

> **Download:** [BMW-Chimes-V2.5-by-dxdragos1.zip](https://github.com/dxdragos1/nbt-evo-chimes-cic/releases/download/v2.5/BMW-Chimes-V2.5-by-dxdragos1.zip): the complete stick package (scripts + sounds), ready to use. It installs over the older versions.
> Forum thread on SpoolStreet: https://www.spoolstreet.com/threads/11799/

All my scripts are free and will stay free. If you enjoy them and want to support the work and testing behind them, you can buy me a coffee: https://revolut.me/dxdragos1

Donations are completely optional and only support my own development time. They don't buy support, warranty or early access. Thank you!

## Important: the PDC on/off switch is gone (since V2.1)
In V2.0, every PDC switch rewrote the CIC's boot flash while the iDrive was running, and one CIC was bricked by it. Writing the boot flash is too dangerous to do on every change, so the PDC sounds are written only once, at the install from the stick. The chimes are normal sound files and are safe to switch as often as you like. **If you have V2.0, please install V2.5.**

## What it does
- New page in the CIC: **Settings > Chimes**, chime set: BMW G-series / BMW i / MINI / Rolls-Royce / Original
- Replaces the 4 main chimes (door/belt/info gongs, in `/mnt/EFS_RO/wave`) with the set you pick. All sets are made from the original sound files, by KClemente.
- **G-series PDC sounds**, written once at the install. They are stored inside the CIC's boot image. The installer reads the image of **your** CIC, checks it completely and refuses any image it does not fully understand; then you still get the chimes and the page.
  - Your start picture stays the same. The new sounds take the place of the spare start picture your CIC never shows (the one for the other screen size), which becomes black. The original PDC sounds stay in the image. Uninstall brings the spare picture back.
- Only the menu option **Full install + removal of DAB and Sirius** frees about 1.1 MB of flash by moving the DAB and Sirius radio programs to the CIC's hard disk (`/mnt/hbdebug/flash_backup/efs`). The other options do not touch them.
- Checks the free space on the CIC's flash and hard disk before writing anything (V2.5).
- Backs up your original sounds before writing, compares every file, and puts the old ones back if something fails.
- If the install menu is not supported on your CIC, the chimes and the page are installed anyway, without the PDC sounds.

## The install menu
| Option | What it does |
|--------|--------------|
| **Install with G30 PDC Sound (Full install)** | chimes, page and the G-series PDC sounds |
| **Install Only chimes (No PDC)** | chimes and page; the boot image is not touched, your PDC sounds stay as they are |
| **Full install + removal of DAB and Sirius** | full install, and DAB + Sirius moved to the hard disk (more free flash) |
| **Uninstall Chimes** | original chimes back, page removed; the PDC sounds stay as they are |
| **Uninstall Chimes and PDC** | everything back as it was |
| **Close** | nothing is changed |

Without a choice, after 30 s it does the Full install (with the G-series PDC sounds, DAB and Sirius are not touched).

## Read before installing
- **The install takes a bit longer when the flash is written.** The bar can stay in one place for a while: do not panic, do not switch the CIC off and do not pull the stick until it says it is done.
- **Do NOT choose "Full install + removal of DAB and Sirius" if you listen to DAB or Sirius radio.** Their programs are moved out of the flash and Uninstall does not put them back.
- Take the stick out when it is done, otherwise it installs again at the next start.
- Keep the folder `CHIMES/CAR` from the stick and copy it to your computer. It holds your own CIC's boot image parts, needed for a repair. It belongs to your car only: do not share it.

## Install
1. Unzip and copy everything to the root of a FAT32 USB stick.
2. Start the car and wait until the CIC is fully up.
3. Plug in the stick and choose **Install with G30 PDC Sound (Full install)** (or wait 30 s). To keep your PDC sounds, choose **Install Only chimes (No PDC)**.
4. When it is done, remove the stick and restart the CIC (hold the volume knob for ~25 s).
5. Pick your chimes in **Settings > Chimes**.
6. The PDC sounds change only after the CIC has slept completely (lock the car, about 20 minutes), not after a restart.

## Get everything original back
- Only the sounds: choose **Original** in Settings > Chimes.
- Everything: plug in the stick and choose **Uninstall Chimes and PDC** (or put an empty `UNINSTALL.TXT` in the root of the stick), then remove the stick and restart the CIC. DAB / Sirius stay on the hard disk.
- **Uninstall Chimes** removes only the chimes and the page; the PDC sounds stay as they are.

## Repair: FORCE.TXT (since V2.2)
Put an empty `FORCE.TXT` in the root of the stick, together with **your own** `CHIMES/CAR` folder. Plugged in after the CIC has started, it writes your car's original boot image back without the menu, also over a boot image that is broken. It only helps if the CIC still starts far enough to read the stick. After a repair that worked, the stick deletes `FORCE.TXT` by itself.

## Reported working
| Car | Head unit | What |
|-----|-----------|------|
| F10 | CIC High, M12051A, HMI B1107-501-1123Q | chimes, Settings page, PDC sounds (V2.0) |
| F01 2009, F25 2012, E91 | CIC | V2.0 install, PDC written on the E91 |
| E90 (K10185A), F10 (M12162A), F30 | CIC | v1.x, chimes only |

Feedback from your cars is welcome!

## Bug reports
Open an [Issue](../../issues) or reply in the forum thread, with your car model, CIC software version and `CHIMES.TXT` and `INSTMENU.TXT` from the stick. Do not post the `CHIMES/CAR` folder.

## Changelog
- **V2.5**: the install first checks the free space on the CIC's hard disk (`/mnt/hbdebug`). Only if there is not enough room, it deletes the two big CarPlay logs (`cpl/logs/cicaalive.log` and `cicplay.log`) and turns the CarPlay logging off, then goes on. CarPlay itself works the same. If there is still no room for the sounds it stops with `HARD DISK FULL`; if there is room only for the sounds, it installs them and the page without the PDC sounds.
- **V2.4**: the page Settings > Chimes should now also show up on older iDrive versions (HMI 0947B, 0920E): the page has its own plugin id (142) instead of 0.
- **V2.3**: new install menu with 6 options (see above). "Install Only chimes" does not write the boot image. DAB and Sirius are moved only with "Full install + removal of DAB and Sirius" (before: at every install). "Uninstall Chimes" keeps the PDC sounds.
- **V2.2**: repair with `FORCE.TXT`, also over a boot image that has its start signature but is broken; the repair now really takes the `CHIMES/CAR` copy from the stick.
- **V2.1**: the PDC on/off switch is removed from Settings > Chimes. The PDC sounds are written to the boot image only at the install from the stick (and back at Uninstall), never while the iDrive is running.
- **V2.0**: chimes selectable in Settings > Chimes; BMW i, MINI and Rolls-Royce sets; G-series PDC sounds; Uninstall in the menu; automatic install after 30 s; installs the chimes also when the install menu is not supported.
- **v1.1.0** (forum only): all chime sets from the original sound files, by KClemente.
- **v1.0.1**: install menu with the iDrive knob; backup also on the CIC's hard disk; 02_RevG and 13_CCG 4.5 dB quieter; safer restore.
- **v1.0**: first release.

## Repository layout
| Path | What it is |
|------|------------|
| [Releases](../../releases) | The complete V2.5 stick package |
| `source/v2.5/copie_scr.plain.sh` | Start script of the stick, in plain text (on the stick it is encoded) |
| `source/v2.5/chm.sh` | The installer: checks, backup, write, uninstall, repair |
| `source/v2.5/chmpdc.c` | Reads the boot image and prepares the one with the PDC sounds (chmpdc 1.1) |
| `source/v2.5/start.sh`, `switch.sh`, `Chimes.xml`, `Chimes.manifest` | The Settings page |
| `stick/`, other files in `source/` | **Old v1.0.1**, kept for reference. For V2.5 use the release zip |

## Links
- NBT style volume popup for CIC: https://www.spoolstreet.com/threads/cic-custom-volume-popup-nbt-style.11798/

## Disclaimer
Use at your own risk. This is not affiliated with or endorsed by BMW. "BMW", "CIC" and "NBT" are used only to describe what the software works with.

## Credits and license
Original sound files, matched and level-adjusted for the CIC: **KClemente**. Thanks to everyone on SpoolStreet for testing and suggestions.

Code: MIT, see [LICENSE](LICENSE). The sound files are BMW audio and are not covered by the MIT license.

### Third-party
`INSTMENU/instmenu` is based on the install menu of the CarPlay stick (modified) and is **not** covered by the MIT license: it is licensed under the PolyForm Noncommercial License 1.0.0 (https://polyformproject.org/licenses/noncommercial/1.0.0). See `INSTMENU-NOTICE.md` in the zip.

Required Notice: Copyright (c) 2026 josemalm32 (https://github.com/josemalm32)
Required Notice: Install menu by jmalm and scrypt_tokens

Made by **dxdragos1**.
