#!/bin/ksh
# Chime styles v1.1.0 by KClemente, MODIFIED from dxdragos1's v1.0.1: choice of 4 chime styles, and a backup that is never overwritten.
#   GONG_SET=BMW|BMWI|MINI|RR says which folder of GONGS/SETS "install" writes (default BMW).
#   GONGS/LAST keeps a copy of what was installed last, so our own sounds are always known as ours, even when the
#   files in GONGS/SETS are changed later. An original already on the hard disk is kept, whatever is on the CIC now.
# The notes below are those of v1.0.1; where they say GONGS/NEW, read GONGS/SETS/<style>.
#   GONGS/NEW still holds the v1.0.1 sounds, only to recognise them on a CIC that has them.
# NBT Evo chimes for CIC v1.0.1 (by dxdragos1): puts the 4 changed chime sounds into the CIC, or puts the originals back.
# The PDC (parking sensor) sounds are not part of v1.0.1: they stay the CIC's own and are never touched.
#   ksh gong.sh install   GONGS/NEW/*.wav -> /mnt/EFS_RO/wave (same names)
#   ksh gong.sh restore   the originals of this CIC -> /mnt/EFS_RO/wave, taken from (first one that is complete):
#                         1. /mnt/hbdebug/gng/backup on the CIC's hard disk (made from this CIC by install)
#                         2. GONGS/BACKUP_CIC on the stick, only if it matches this CIC
#                         3. GONGS/ORIGINALS_E90 on the stick, only if the new chimes are on the CIC
# Only with INSTALL/PLUGIN on the stick (not in the release; a stick without it removes a page installed earlier):
# the iDrive page Settings > NBT Chimes (plugin INSTALL/PLUGIN/PopupGng, a copy of the Volume Popup's page with its
# own texts and paths) switches between the two without a stick: it runs /mnt/hbdebug/gng/switch.sh, which runs the
# copy of this script on the hard disk with GONG_USB=/mnt/hbdebug/gng (GONGS/NEW and GONGS/PREV_1.0 are there too).
# Hard disk /mnt/hbdebug/gng (never the flash): gong.sh, switch.sh, start.sh, version, state/menu, page.txt (log of the
# page), backup/ (this CIC's originals), GONGS/NEW, GONGS/PREV_1.0, apps/volume/modern (there = NBT Evo chimes are on).
# Flash: only what the CIC reads from there: the 4 sounds in /mnt/EFS_RO/wave and the page's plugin in
# /mnt/EFS_RO/Hmi/data/ro/Plugins/GNG (PopupGng.so/.xml/.manifest, ~8 KB).
# Safety:
#  - Install replaces only files that already exist in /mnt/EFS_RO/wave. Restore may also put back one that is missing.
#  - Before the first install the CIC's own files are copied to GONGS/BACKUP_CIC on the stick and to
#    /mnt/hbdebug/gng/backup on the hard disk, and compared byte by byte; without a good backup nothing is written.
#  - A stick backup from another car (its files differ from this CIC's originals) is moved aside to
#    GONGS/BACKUP_OTHER_CIC_<n>, never deleted, and a new one is made from this CIC.
#  - Each file is copied as NAME.new, compared, renamed over the old one and compared again.
#    An error puts back the files already changed, from the backup.
#  - The flash is writable only while the sounds and the plugin are written, then read only again. The CIC is not restarted.
# v1.0.1 (2026.12.28): restore works with a sound missing on the CIC; a stick backup of another car is never used;
#   backup on the hard disk; the 02_RevG and 13_CCG chimes are 4.5 dB quieter (as loud as the originals);
#   the iDrive page Settings > NBT Chimes.
# Report: GONG.TXT on the stick. GONG_PROGRESS (a file) gets "<pct> <text>" or "ERR <text>" for the screen.
PATH=/bin:/usr/bin:/sbin:/usr/sbin:/opt/bin:/mnt/EFS_RO/opt/bin:/mnt/EFS_RO/bin:/proc/boot
export PATH
umask 022
USB=${GONG_USB:-/fs/usb0}
FLASH=/mnt/EFS_RO
W=$FLASH/wave
G="$USB/GONGS"
SET=${GONG_SET:-BMW}
case "$SET" in BMW|BMWI|MINI|RR) ;; *) echo "UNKNOWN STYLE $SET"; echo "ERR UNKNOWN STYLE - SEE GONG.TXT" > "${GONG_PROGRESS:-/tmp/gong_progress}"; exit 2;; esac
SETS="$G/SETS"
NEW="$SETS/$SET"
LAST="$G/LAST"
BK="$G/BACKUP_CIC"
ORIG="$G/ORIGINALS_E90"
# the new chimes of earlier versions (v1.0: 02_RevG and 13_CCG were louder): known as ours, never taken for originals
PREV="$G/PREV_1.0"
HDD=/mnt/hbdebug
HG=$HDD/gng
HBK=$HG/backup
PLUGINS=$FLASH/Hmi/data/ro/Plugins
PLUG=$PLUGINS/GNG
PFILES="PopupGng.so PopupGng.xml PopupGng.manifest"
PSRC="$USB/INSTALL/PLUGIN"
FILES="13_CCG_22050_Lo.wav 02_RevG_22050_3x_Lo.wav 11_DG_22050_Lo.wav 04_IMG_22050_3x_Lo.wav"
P=${GONG_PROGRESS:-/tmp/gong_progress}
echo "=== gong.sh $1 (NBT Evo chimes for CIC v1.0.1 by dxdragos1, 2026.12.28; Chime styles v1.1.0 by KClemente) from $USB, style $SET"
prog() { echo "$*" > "$P"; }
flush() { /bin/sync 2>/dev/null; sync 2>/dev/null; }
RW=0
ro() { if [ "$RW" = 1 ]; then flush; mount -ur "$FLASH" || mount -u -r /dev/fs0p3 "$FLASH" || echo "REMOUNT_RO_FAIL (read only again after the restart)"; RW=0; flush; fi; }
fail() { echo "FAILED $*"; ro; flush; prog "ERR $* - SEE GONG.TXT"; exit 86; }
size() { set -- $(ls -l "$1" 2>/dev/null); echo "$5"; }
# all 4 files are in folder $1
complete() { for F in $FILES; do [ -f "$1/$F" ] || return 1; done; return 0; }
# the sound $1 on the CIC is one of our chimes (any style, the last installed ones, or v1.0 / v1.0.1)
ours() { for D in "$SETS"/* "$LAST" "$G/NEW" "$PREV"; do cmp -s "$W/$1" "$D/$1" 2>/dev/null && return 0; done; return 1; }
# the files in folder $1 can be this CIC's originals: each sound on the CIC is that file, one of ours, or missing,
# or the file is the same as the original kept on the hard disk
matches() { for F in $FILES; do [ -f "$W/$F" ] && [ -f "$1/$F" ] || continue; cmp -s "$W/$F" "$1/$F" || ours "$F" || cmp -s "$HBK/$F" "$1/$F" 2>/dev/null || return 1; done; return 0; }
# copies $1 to $2 next to it, compares, renames (nothing to do when they are the same already)
put() { cmp -s "$1" "$2" 2>/dev/null && return 0; rm -f "$2.part"; cp "$1" "$2.part" && cmp -s "$1" "$2.part" && mv -f "$2.part" "$2" && cmp -s "$1" "$2" || { rm -f "$2.part"; return 1; }; }
mkd() { [ -d "$1" ] || mkdir "$1"; }

# the first test of v1.0.1 kept its files in /mnt/hbdebug/gong: same disk, renamed
if [ -d "$HDD/gong" ] && [ ! -d "$HG" ]; then mv "$HDD/gong" "$HG" && echo "HDD_FOLDER_RENAMED $HDD/gong -> $HG"; fi
# run from the stick (not from the iDrive page)
STICK=1
[ "$USB" = "$HG" ] && STICK=

case "$1" in
install) SRC="$NEW"; WHAT="$SET CHIMES";;
restore)
 SRC=; WHAT="ORIGINALS"
 if complete "$HBK"; then SRC="$HBK"; echo "BACKUP_HDD complete"
 elif complete "$BK" && matches "$BK"; then SRC="$BK"; echo "BACKUP_CIC complete and from this CIC"
 else
  complete "$BK" && echo "BACKUP_CIC is from another CIC: not used"
  # No backup from this CIC: use the stock E90/F10 sounds, but only if the new chimes are really on it.
  ON=0
  for F in $FILES; do ours "$F" && ON=1; done
  [ "$ON" = 1 ] || { echo "NO_BACKUP and the new chimes are not on this CIC"; prog "100 NOTHING TO RESTORE - ORIGINALS ARE ON"; exit 0; }
  echo "NO_BACKUP_OF_THIS_CIC: using ORIGINALS_E90"; SRC="$ORIG"
 fi;;
*) echo "USAGE gong.sh install|restore"; exit 2;;
esac
echo "SOURCE $SRC"
echo "--- before"; df -k "$FLASH"; ls -l "$W"

# 1. Checks: nothing is written before all of them pass
prog "5 CHECKING"
type cmp >/dev/null 2>&1 || fail "CMP MISSING ON THE CIC"
[ -d "$W" ] || fail "NO SOUND FOLDER ON THE CIC"
NEED=0
for F in $FILES; do
 # restore may put back a sound that is missing on the CIC
 [ -f "$W/$F" ] || [ "$1" = restore ] || fail "NOT ON THE CIC: $F"
 [ -f "$W/$F" ] || echo "MISSING_ON_CIC $F (restore puts it back)"
 [ -f "$SRC/$F" ] || fail "NOT ON THE STICK: $F"
 S=$(size "$SRC/$F"); case "$S" in ''|*[!0-9]*) S=0;; esac
 [ "$S" -gt 44 ] || fail "EMPTY FILE ON THE STICK: $F"
 [ "$S" -gt "$NEED" ] && NEED=$S
 echo "OK $F cic $(size "$W/$F") source $S"
done
# the page's plugin (install from the stick, with the hard disk there)
PAGE=
if [ "$1" = install ] && [ -n "$STICK" ] && [ -d "$HDD" ]; then
 PAGE=1
 for F in $PFILES; do [ -f "$PSRC/$F" ] || PAGE=; done
 if [ -n "$PAGE" ]; then
  for F in $PFILES; do S=$(size "$PSRC/$F"); case "$S" in ''|*[!0-9]*) S=0;; esac; NEED=$((NEED + S)); done
  [ -f "$PLUG/PopupGng.manifest" ] || [ ! -d "$PLUG" ] || { echo "PLUGINS/GNG holds something else: page not installed"; PAGE=; }
 else
  echo "NO_PAGE (INSTALL/PLUGIN not complete on the stick)"
 fi
fi
# a stick without the page (no INSTALL/PLUGIN) takes away the page of an earlier test, when it is ours
CLEAN=
if [ -n "$STICK" ] && [ ! -d "$PSRC" ] && [ -f "$PLUG/PopupGng.manifest" ] && grep "<name>PopupGng</name>" "$PLUG/PopupGng.manifest" > /dev/null 2>&1; then
 CLEAN=1
 echo "PAGE_TO_REMOVE $PLUG (not on this stick)"
fi
AV=; T1=
for TOKEN in $(df -k "$FLASH" 2>/dev/null); do case "$TOKEN" in *%) AV=$T1;; esac; T1=$TOKEN; done
case "$AV" in ''|*[!0-9]*) AV=;; esac
echo "FLASH_FREE_KB ${AV:-?} NEED_KB $((NEED/1024 + 64))"
[ -n "$AV" ] && [ "$AV" -lt $((NEED/1024 + 64)) ] && fail "NOT ENOUGH SPACE"

# 2. Backup of this CIC's own files (install only)
if [ "$1" = install ]; then
 prog "15 SAVING THE ORIGINAL SOUNDS"
 # a stick backup from another car is moved aside, never used here
 if [ -d "$BK" ] && ! matches "$BK"; then
  n=1; while [ -e "$G/BACKUP_OTHER_CIC_$n" ]; do n=$((n+1)); done
  mv "$BK" "$G/BACKUP_OTHER_CIC_$n" || fail "CANNOT MOVE THE BACKUP OF ANOTHER CIC"
  echo "BACKUP_CIC was from another CIC: moved to GONGS/BACKUP_OTHER_CIC_$n"
 fi
 mkd "$BK" || fail "CANNOT MAKE BACKUP FOLDER"
 for F in $FILES; do
  if [ -f "$BK/$F" ]; then echo "BACKUP_EXISTS $F"; continue; fi
  if [ -f "$HBK/$F" ]; then put "$HBK/$F" "$BK/$F" || fail "BACKUP FAILED $F"; echo "BACKUP_FROM_HDD $F"; continue; fi
  if ours "$F"; then echo "BACKUP_SKIPPED $F (the CIC already has a new sound)"; continue; fi
  put "$W/$F" "$BK/$F" || fail "BACKUP FAILED $F"
  echo "BACKUP $F"
 done
 flush
 # the same on the hard disk, so restore and the iDrive page need no stick; a hard disk problem does not stop the install
 if [ -d "$HDD" ]; then
  HOK=1
  mkd "$HG" || HOK=0
  [ "$HOK" = 1 ] && { mkd "$HBK" || HOK=0; }
  if [ "$HOK" = 1 ]; then
   for F in $FILES; do
    if [ -f "$HBK/$F" ]; then
     # the first backup is the original: never replaced
     echo "HDD_BACKUP_KEPT $F"
    elif ! ours "$F"; then
     # the CIC still has its own sound: that is the original
     put "$W/$F" "$HBK/$F" && echo "HDD_BACKUP $F" || { echo "HDD_BACKUP_FAILED $F"; rm -f "$HBK/$F"; }
    elif [ -f "$BK/$F" ]; then
     put "$BK/$F" "$HBK/$F" && echo "HDD_BACKUP_FROM_STICK $F" || { echo "HDD_BACKUP_FAILED $F"; rm -f "$HBK/$F"; }
    else
     echo "HDD_BACKUP_NONE $F (no original known)"
    fi
   done
   if [ -n "$STICK" ] && [ -n "$PAGE" ]; then
    # what the iDrive page needs on the hard disk
    HOK2=1
    for D in "$HG/GONGS" "$HG/GONGS/NEW" "$HG/GONGS/PREV_1.0" "$HG/state" "$HG/apps" "$HG/apps/volume"; do mkd "$D" || HOK2=0; done
    for F in $FILES; do
     put "$NEW/$F" "$HG/GONGS/NEW/$F" || HOK2=0
     [ -f "$PREV/$F" ] && { put "$PREV/$F" "$HG/GONGS/PREV_1.0/$F" || HOK2=0; }
    done
    put "$0" "$HG/gong.sh" && chmod 755 "$HG/gong.sh" || HOK2=0
    for F in switch.sh start.sh; do put "$USB/INSTALL/$F" "$HG/$F" && chmod 755 "$HG/$F" || HOK2=0; done
    echo "1.0.1" > "$HG/version" || HOK2=0
    # the page's start guard: the plugin takes one try at every start, start.sh gives them back
    echo 3 > "$HG/state/menu" || HOK2=0
    flush
    if [ "$HOK2" = 1 ]; then echo "HDD_PAGE_FILES ok"; else echo "HDD_PAGE_FILES_FAILED: page not installed"; PAGE=; fi
   fi
   ls -lR "$HG"
  else
   echo "HDD_BACKUP_FAILED (no folder $HBK): the stick backup is used, no page"
   PAGE=
  fi
 else
  echo "NO_HDD ($HDD missing): backup on the stick only, no page"
 fi
fi

# 3. Write
prog "30 UNLOCKING THE FLASH"
flush
mount -uw "$FLASH" || mount -u -w /dev/fs0p3 "$FLASH" || fail "FLASH NOT WRITABLE"
RW=1
DONE=
N=0; PC=30
for F in $FILES; do
 PC=$((PC + 15))
 prog "$PC WRITING $F"
 if cmp -s "$W/$F" "$SRC/$F"; then echo "SAME $F"; continue; fi
 rm -f "$W/$F.new"
 if cp "$SRC/$F" "$W/$F.new" && cmp -s "$W/$F.new" "$SRC/$F" && chmod 555 "$W/$F.new" && mv -f "$W/$F.new" "$W/$F" && cmp -s "$W/$F" "$SRC/$F"; then
  echo "WRITTEN $F"; DONE="$DONE $F"; N=$((N+1)); flush
 else
  rm -f "$W/$F.new"
  echo "WRITE_FAILED $F"
  # put back what was already changed (install only: restore has nothing older to go back to)
  if [ "$1" = install ]; then
   for R in $DONE $F; do
    [ -f "$BK/$R" ] || continue
    cmp -s "$W/$R" "$BK/$R" && continue
    cp "$BK/$R" "$W/$R.new" && cmp -s "$W/$R.new" "$BK/$R" && chmod 555 "$W/$R.new" && mv -f "$W/$R.new" "$W/$R" && echo "ROLLED_BACK $R" || echo "ROLLBACK_FAILED $R"
   done
  fi
  fail "WRITE FAILED $F"
 fi
done
# the iDrive page: the library first and the manifest last (the iDrive only loads folders with a manifest)
if [ -n "$PAGE" ]; then
 prog "92 SETTINGS PAGE"
 POK=1
 mkd "$PLUG" && chmod 755 "$PLUG" || POK=0
 for F in $PFILES; do
  [ "$POK" = 1 ] || break
  put "$PSRC/$F" "$PLUG/$F" && chmod 555 "$PLUG/$F" || POK=0
 done
 if [ "$POK" = 1 ]; then echo "PAGE_INSTALLED $PLUG"; else rm -f "$PLUG/PopupGng.manifest"; echo "PAGE_FAILED (the sounds are in; no page)"; fi
 ls -l "$PLUG"
fi
# the manifest first, so the iDrive stops loading the folder
if [ -n "$CLEAN" ]; then
 rm -f "$PLUG/PopupGng.manifest" "$PLUG/PopupGng.so" "$PLUG/PopupGng.xml"
 rmdir "$PLUG" 2>/dev/null
 if [ -e "$PLUG/PopupGng.manifest" ]; then echo "PAGE_REMOVE_FAILED"; else echo "PAGE_REMOVED $PLUG"; fi
fi
ro
# what is on the CIC now, for the next run (a problem here does not matter for the sounds)
if [ "$1" = install ]; then
 mkd "$LAST"
 for F in $FILES; do put "$SRC/$F" "$LAST/$F" || echo "LAST_FAILED $F"; done
fi
ls -l "$W"
echo "DONE $WHAT: $N changed"
# for the iDrive page: which of the two is on now
if [ -d "$HG/apps/volume" ]; then
 if [ "$1" = install ]; then : > "$HG/apps/volume/modern"; else rm -f "$HG/apps/volume/modern"; fi
fi
flush
if [ "$N" = 0 ]; then prog "100 NOTHING TO CHANGE - ALREADY ON"
elif [ "$1" = install ]; then prog "100 DONE - REMOVE THE STICK, RESTART THE CIC"
else prog "100 ORIGINALS BACK - RESTART THE CIC"; fi
exit 0
