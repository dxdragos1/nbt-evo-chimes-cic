#!/bin/ksh
# NBT Evo chimes for CIC v1.0 (by dxdragos1): puts the 4 changed chime sounds into the CIC, or puts the originals back.
# The PDC (parking sensor) sounds are not part of v1.0: they stay the CIC's own and are never touched.
#   ksh gong.sh install   GONGS/NEW/*.wav -> /mnt/EFS_RO/wave (same names)
#   ksh gong.sh restore   GONGS/BACKUP_CIC/*.wav (taken from this CIC before the first install) -> /mnt/EFS_RO/wave;
#                         without that backup, and only if the new chimes are on the CIC: GONGS/ORIGINALS_E90/*.wav
# Safety:
#  - Only files that already exist in /mnt/EFS_RO/wave are replaced; nothing is added or deleted there.
#  - Before the first install the CIC's own files are copied to GONGS/BACKUP_CIC and compared byte by byte;
#    without a good backup nothing is written. An existing backup is never overwritten.
#  - Each file is copied as NAME.new, compared, renamed over the old one and compared again.
#    An error puts back the files already changed, from the backup.
#  - The flash is writable only while the files are written, then read only again. Nothing outside
#    /mnt/EFS_RO/wave is touched, and the CIC is not restarted.
# Report: GONG.TXT on the stick. GONG_PROGRESS (a file) gets "<pct> <text>" or "ERR <text>" for the screen.
PATH=/bin:/usr/bin:/sbin:/usr/sbin:/opt/bin:/mnt/EFS_RO/opt/bin:/mnt/EFS_RO/bin:/proc/boot
export PATH
umask 022
USB=${GONG_USB:-/fs/usb0}
FLASH=/mnt/EFS_RO
W=$FLASH/wave
G="$USB/GONGS"
NEW="$G/NEW"
BK="$G/BACKUP_CIC"
ORIG="$G/ORIGINALS_E90"
FILES="13_CCG_22050_Lo.wav 02_RevG_22050_3x_Lo.wav 11_DG_22050_Lo.wav 04_IMG_22050_3x_Lo.wav"
P=${GONG_PROGRESS:-/tmp/gong_progress}
echo "=== gong.sh $1 (NBT Evo chimes for CIC v1.0 by dxdragos1, 2026.12.27)"
prog() { echo "$*" > "$P"; }
flush() { /bin/sync 2>/dev/null; sync 2>/dev/null; }
RW=0
ro() { if [ "$RW" = 1 ]; then flush; mount -ur "$FLASH" || mount -u -r /dev/fs0p3 "$FLASH" || echo "REMOUNT_RO_FAIL (read only again after the restart)"; RW=0; flush; fi; }
fail() { echo "FAILED $*"; ro; flush; prog "ERR $* - SEE GONG.TXT"; exit 86; }
size() { set -- $(ls -l "$1" 2>/dev/null); echo "$5"; }

case "$1" in
install) SRC="$NEW"; WHAT="NEW CHIMES";;
restore)
 SRC="$BK"; WHAT="ORIGINALS"
 for F in $FILES; do [ -f "$BK/$F" ] || SRC=; done
 if [ -z "$SRC" ]; then
  # No backup from this CIC: use the stock E90/F10 sounds, but only if the new chimes are really on it.
  ON=0
  for F in $FILES; do [ -f "$NEW/$F" ] && cmp -s "$W/$F" "$NEW/$F" 2>/dev/null && ON=1; done
  [ "$ON" = 1 ] || { echo "NO_BACKUP_CIC and the new chimes are not on this CIC"; prog "100 NOTHING TO RESTORE - ORIGINALS ARE ON"; exit 0; }
  echo "NO_FULL_BACKUP_CIC: using ORIGINALS_E90"; SRC="$ORIG"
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
 [ -f "$W/$F" ] || fail "NOT ON THE CIC: $F"
 [ -f "$SRC/$F" ] || fail "NOT ON THE STICK: $F"
 S=$(size "$SRC/$F"); case "$S" in ''|*[!0-9]*) S=0;; esac
 [ "$S" -gt 44 ] || fail "EMPTY FILE ON THE STICK: $F"
 [ "$S" -gt "$NEED" ] && NEED=$S
 echo "OK $F cic $(size "$W/$F") stick $S"
done
AV=; T1=
for TOKEN in $(df -k "$FLASH" 2>/dev/null); do case "$TOKEN" in *%) AV=$T1;; esac; T1=$TOKEN; done
case "$AV" in ''|*[!0-9]*) AV=;; esac
echo "FLASH_FREE_KB ${AV:-?} NEED_KB $((NEED/1024 + 64))"
[ -n "$AV" ] && [ "$AV" -lt $((NEED/1024 + 64)) ] && fail "NOT ENOUGH SPACE"

# 2. Backup of this CIC's own files (first install only)
if [ "$1" = install ]; then
 prog "15 SAVING THE ORIGINAL SOUNDS"
 [ -d "$BK" ] || mkdir "$BK" || fail "CANNOT MAKE BACKUP FOLDER"
 for F in $FILES; do
  if [ -f "$BK/$F" ]; then echo "BACKUP_EXISTS $F"; continue; fi
  if cmp -s "$W/$F" "$NEW/$F"; then echo "BACKUP_SKIPPED $F (the CIC already has the new sound)"; continue; fi
  cp "$W/$F" "$BK/$F.part" && cmp -s "$W/$F" "$BK/$F.part" && mv "$BK/$F.part" "$BK/$F" || { rm -f "$BK/$F.part"; fail "BACKUP FAILED $F"; }
  echo "BACKUP $F"
 done
 flush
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
ro
ls -l "$W"
echo "DONE $WHAT: $N changed"
flush
if [ "$N" = 0 ]; then prog "100 NOTHING TO CHANGE - ALREADY ON"
elif [ "$1" = install ]; then prog "100 DONE - REMOVE THE STICK, RESTART THE CIC"
else prog "100 ORIGINALS BACK - RESTART THE CIC"; fi
exit 0
