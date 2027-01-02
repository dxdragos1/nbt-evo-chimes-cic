#!/bin/ksh
# BMW Chimes V2.5 for CIC (by dxdragos1, chime sounds from the original G-series files by KClemente)
# The engine. On the stick: CHIMES/chm.sh (run by copie_scr.sh from a copy in /tmp). On the CIC: /mnt/hbdebug/chm/chm.sh,
# run by Settings > Chimes through /mnt/HBpersistence/chm/switch.sh.
#   chm.sh install      (stick) chimes + Settings page + G-series PDC sounds in the boot image. CHM_PDC=keep: the boot
#                       image is not touched (original PDC sounds); CHM_DAB=1: DAB + Sirius moved to the hard disk first
#   chm.sh uninstall    (stick) original boot image, chimes, page removed. CHM_PDC=keep: only the chimes and the page,
#                       the boot image and its copy ($HD/pdc) stay
#   chm.sh uninstall    (stick) original chimes, original boot image (PDC), page and files removed
#   chm.sh recover      (stick) the boot image has no start signature (a write that was cut off): written again
#   chm.sh recover force (stick, FORCE.TXT) the original image M of this car (CHIMES/CAR) is written over any image that
#                       has its signature but is not M (G, O, or one not known byte for byte: a broken one)
#   chm.sh sig          exit 0 = the boot image has its start signature, 1 = it has not, 2 = cannot tell
#   chm.sh page ARG     (Settings page) ARG = bmw|bmwi|mini|rr|orig (chime set); on|off (PDC) are ignored since V2.1
# The 4 chimes are files in /mnt/EFS_RO/wave (written as NAME.new, compared, renamed, compared; the old ones go back on
# any error). The 8 PDC sounds are inside the boot image (start of /dev/fs0p2, image 1). At the install, PDC/chmpdc
# reads THIS CIC's boot image and makes the parts (in files, nothing written): M = the image as it is; O and G = the
# same image where the start picture this CIC never shows (splash_narrow.png on a 1280x480 CIC; the shown one is
# untouched) is black and holds the G sounds in its padding. O (original PDC) and G (G-series PDC) differ only in the
# 8 directory entries, in the first 256 KB (unit 0). It refuses any image it does not understand completely, and a
# flash without an emergency image. The parts stay on the hard disk (pdc) and as a copy on the stick (CAR).
# Boot image writes (proven order): unit(s) written with the first 4 bytes FF (no start signature: if the write is cut off
# the IPL starts the emergency image 2 instead of a broken image 1), compared, then the 4 signature bytes alone, compared
# again. 3 tries, then 3 tries of the state before. Only a boot image known byte for byte is ever written over:
# M (the image before), G or O. flashit must be the CIC's known one and runs from a copy in the RAM.
# A new boot image is used after the CIC has slept completely (cold start), not after a restart.
# V2.1: the boot image (PDC) is written only from the stick (install, uninstall, recover), never from the page: the
#   page has no PDC switch any more and chm.sh page on|off does nothing (a boot write while the iDrive runs bricked a CIC).
# V2.2: recover force (FORCE.TXT on the stick): a boot image with its signature but broken was never repaired
#   (recover wrote only when the signature was missing); with FORCE.TXT the original M of this car is written.
# V2.5: the install checks the room on the hard disk before it writes anything. Only when there is not enough, the two big
#   CarPlay logs are deleted and the CarPlay logging is turned off (as the F10 cleanup script does, no copy on the stick).
# V2.4: the page has its own plugin number (142, was 0): on older iDrive versions a page with 0 is missing in Settings.
# V2.3: three installs in the menu: G30 PDC sounds (the default after 30 s), original PDC sounds kept (no boot write),
#   G30 PDC + DAB and Sirius moved to the hard disk (before V2.3 every install moved them). Two uninstalls: only the
#   chimes (the boot image and the parts of this CIC stay, for a later full uninstall) or chimes and PDC.
# v1.2.1: the install first moves the DAB and Sirius radio programs from the flash to the hard disk (free_extra).
# All in functions; main is on the last line: a file that was cut off does nothing.
PATH=/bin:/usr/bin:/sbin:/usr/sbin:/opt/bin:/mnt/EFS_RO/opt/bin:/mnt/EFS_RO/bin:/proc/boot
export PATH
umask 022
VER=2.5
DEV=/dev/fs0p2
FLASHSIZE="0x08000000 [= 512 x 0x40000]"
RAWDEV=/dev/fs0
SHOWN=/etc/splash.png
HEADSZ=
U0SZ=262144
FLASH=/mnt/EFS_RO
W=$FLASH/wave
PLUGINS=$FLASH/Hmi/data/ro/Plugins
PLUG=$PLUGINS/CHM
PFILES="Chimes.so Chimes.xml Chimes.manifest"
OLDPLUG=$PLUGINS/GNG
HB=/mnt/HBpersistence/chm
HDD=/mnt/hbdebug
HD=$HDD/chm
GBK=$HDD/gng/backup
SETS=$HD/SETS
PX=${CHM_PX:-$HD/pdc/}
STK=${CHM_STICK:-}
P=${CHM_PROGRESS:-}
# 1: the menu does not work on this CIC (no sure warning on the screen): the boot flash is not written
NOMENU=${CHM_NOMENU:-}
# keep: the PDC sounds stay as they are (no boot write); anything else: G-series. DAB=1: DAB + Sirius off the flash
PDCM=${CHM_PDC:-g}
DAB=${CHM_DAB:-}
T=/tmp/chm_
LOCK=/tmp/chm.lock
FILES="13_CCG_22050_Lo.wav 02_RevG_22050_3x_Lo.wav 11_DG_22050_Lo.wav 04_IMG_22050_3x_Lo.wav"
SETDIRS="BMW BMWI MINI RR ORIG"
CARP="SIG4 FF4 G0 O0 M0 GR MR HEAD"
PARTS="SIG4 FF4 G0 O0 M0 GR MR flashit.ref"
WAVS="PDCBeep.wav PDCBeepStart.wav PDCBeepLoop.wav PDCBeepEnd.wav PDCBeepRear.wav PDCBeepRearStart.wav PDCBeepRearLoop.wav PDCBeepRearEnd.wav"
XDIR=$FLASH/usr/bin
XBK=$HDD/flash_backup/efs
XFILES="dev-dabpnp dev-dabatr2740 srv-siriustuner"
GONE=
CLEANED=
NOROOM=
RW=0
FL=
RECOVERY=

say() {
 print -r -- "$*"
}

prog() {
 [ -n "$P" ] && print -r -- "$*" > "$P"
 return 0
}

flush() {
 sync
 return 0
}

# always false: "test || refuse SCREEN LOG || return 1"
refuse() {
 say "STOPPED: $2"
 prog "ERR $1"
 flush
 return 1
}

size_of() {
 SIZE=
 set -- $(ls -l "$1" 2>/dev/null)
 case "$5" in '' | *[!0-9]*) ;; *) SIZE=$5 ;; esac
}

# KB_FREE: the number before the first nn% of df -k
free_kb() {
 KB_FREE=
 PREV=
 for WD in $(df -k "$1" 2>/dev/null); do
  case "$WD" in *%) case "$PREV" in '' | *[!0-9]*) ;; *) KB_FREE=$PREV; break ;; esac ;; esac
  PREV=$WD
 done
}

# V2.5: from the F10 cleanup script v2: the two big CarPlay logs (up to 150 MB), only called when there is no room. Emptied
# first (frees the room even while CarPlay has them open), then deleted; without logs.on CarPlay writes no more such logs
# and works the same. Nothing else is touched. $1: percent on the screen
clean_carplay() {
 CPL=$HDD/cpl
 for CF in cicaalive.log cicplay.log; do
  [ -s "$CPL/logs/$CF" ] || continue
  prog "$1 HARD DISK FULL - DELETING CARPLAY LOGS"
  size_of "$CPL/logs/$CF"
  cat /dev/null > "$CPL/logs/$CF"
  rm -f "$CPL/logs/$CF"
  if [ -s "$CPL/logs/$CF" ]; then say "cleanup: $CF not deleted"; else say "cleanup: $CF deleted, ${SIZE:-?} bytes"; CLEANED=1; fi
 done
 [ -n "$CLEANED" ] || { say "cleanup: no CarPlay logs to delete"; return 0; }
 if [ -f "$CPL/logs.on" ]; then
  rm -f "$CPL/logs.on"
  if [ -f "$CPL/logs.on" ]; then say "cleanup: CarPlay logging not turned off"; else say "cleanup: CarPlay logging turned off"; fi
 fi
 flush
 sleep 3
}

# room KB PERCENT: true when the hard disk has KB free (or df gives nothing), if need be after the cleanup
room() {
 free_kb "$HDD"
 [ -n "$KB_FREE" ] || { say "hard disk: df gave nothing, space not checked"; return 0; }
 say "hard disk: $1 KB needed, $KB_FREE KB free"
 [ "$KB_FREE" -ge "$1" ] && return 0
 clean_carplay "$2"
 free_kb "$HDD"
 say "hard disk: ${KB_FREE:-?} KB free after the cleanup"
 [ -z "$KB_FREE" ] || [ "$KB_FREE" -ge "$1" ]
}

mkd() {
 [ -d "$1" ] || mkdir "$1"
}

# copy, compare (nothing to do when they are the same already)
put() {
 cmp -s "$1" "$2" 2>/dev/null && return 0
 rm -f "$2.part"
 cp "$1" "$2.part" && cmp -s "$1" "$2.part" && mv -f "$2.part" "$2" && cmp -s "$1" "$2" && return 0
 rm -f "$2.part"
 return 1
}

rw() {
 mount -uw "$FLASH" || mount -u -w /dev/fs0p3 "$FLASH" || { say "FLASH NOT WRITABLE"; return 1; }
 RW=1
}

ro() {
 [ "$RW" = 1 ] || return 0
 flush
 mount -ur "$FLASH" || mount -u -r /dev/fs0p3 "$FLASH" || say "REMOUNT_RO_FAIL (read only again after the restart)"
 RW=0
 flush
}

# one at a time (the stick and the page): waits up to $1 s; a lock of a process that is gone is taken over
lock() {
 n=0
 until (set -C; print -r -- $$ > "$LOCK") 2>/dev/null; do
  OLD=
  [ -f "$LOCK" ] && read OLD < "$LOCK"
  if [ -n "$OLD" ] && ! kill -0 "$OLD" 2>/dev/null; then rm -f "$LOCK"; continue; fi
  [ $n -ge "$1" ] && { say "BUSY (lock of pid $OLD)"; return 1; }
  sleep 1
  n=$((n + 1))
 done
 return 0
}

unlock() {
 OLD=
 [ -f "$LOCK" ] && read OLD < "$LOCK"
 [ "$OLD" = $$ ] && rm -f "$LOCK"
 return 0
}

# ---------------------------------------------------------------- the 4 chimes

# SD: folder of a set
setdir() {
 case "$1" in
 bmw) SD=BMW ;;
 bmwi) SD=BMWI ;;
 mini) SD=MINI ;;
 rr) SD=RR ;;
 orig) SD=ORIG ;;
 *) SD= ;;
 esac
}

complete() {
 for F in $FILES; do
  size_of "$1/$F"
  [ -n "$SIZE" ] && [ "$SIZE" -gt 44 ] || return 1
 done
 return 0
}

# CUR: which set is on the CIC now (bmw, bmwi, mini, rr, orig or other), from the sets in folder $1
current_set() {
 CUR=other
 for N in bmw bmwi mini rr orig; do
  setdir $N
  complete "$1/$SD" || continue
  ALL=1
  for F in $FILES; do cmp -s "$W/$F" "$1/$SD/$F" || { ALL=; break; }; done
  [ -n "$ALL" ] && { CUR=$N; break; }
 done
 say "CHIMES ON THE CIC: $CUR"
}

# the page shows the set whose marker is there (none = BMW G-series)
set_markers() {
 mkd "$HB/s" || return 0
 rm -f "$HB/s/orig" "$HB/s/bmwi" "$HB/s/mini" "$HB/s/rr" "$HB/s/x6"
 case "$1" in bmwi | mini | rr | orig) : > "$HB/s/$1" ;; esac
 flush
}

put_wave() {
 rm -f "$2.new"
 cp "$1" "$2.new" && cmp -s "$1" "$2.new" && chmod 555 "$2.new" && mv -f "$2.new" "$2" && cmp -s "$1" "$2" && return 0
 rm -f "$2.new"
 return 1
}

# apply_set NAME: the set from $SETS/<folder> into /mnt/EFS_RO/wave
apply_set() {
 setdir "$1"
 [ -n "$SD" ] || { say "UNKNOWN SET $1"; return 2; }
 S="$SETS/$SD"
 complete "$S" || refuse "SET $SD MISSING ON THE CIC" "$S not complete" || return 1
 [ -d "$W" ] || refuse "NO SOUND FOLDER ON THE CIC" "no $W" || return 1
 N=0
 for F in $FILES; do
  # missing only after a power cut while it was written in place (see below): allowed when the backup of the
  # originals has it
  [ -f "$W/$F" ] || [ -f "$GBK/$F" ] || refuse "SOUND MISSING ON THE CIC" "no $W/$F" || return 1
  cmp -s "$S/$F" "$W/$F" || N=$((N + 1))
 done
 if [ $N = 0 ]; then say "SET $1 is on already"; return 0; fi
 # space: each sound is written as NAME.new next to the old one; sounds that get smaller first; 16 KB reserve.
 # When the flash has no room for that (an E90 had 41 KB free), the old sound is deleted first and the new one
 # written in its place: the old one is kept in /tmp (put back if the write fails) and on the hard disk.
 ORDER=
 LATER=
 for F in $FILES; do
  size_of "$W/$F"; O=${SIZE:-0}
  size_of "$S/$F"; Z=${SIZE:-0}
  if [ "$Z" -le "$O" ]; then ORDER="$ORDER $F"; else LATER="$LATER $F"; fi
 done
 ORDER="$ORDER $LATER"
 free_kb "$FLASH"
 if [ -n "$KB_FREE" ]; then
  LEFT=$KB_FREE
  for F in $ORDER; do
   cmp -s "$W/$F" "$S/$F" && continue
   size_of "$W/$F"; O=${SIZE:-0}
   size_of "$S/$F"; Z=${SIZE:-0}
   K=$(((Z + 1023) / 1024))
   if [ "$LEFT" -ge $((K + 16)) ]; then
    [ "$Z" -gt "$O" ] && LEFT=$((LEFT - K + O / 1024))
   else
    [ $((LEFT + O / 1024)) -ge $((K + 16)) ] || refuse "NOT ENOUGH SPACE IN THE CIC FLASH" "$F needs $((K + 16)) KB, $LEFT KB left + $((O / 1024)) KB of the old sound" || return 1
    LEFT=$((LEFT - K + O / 1024))
   fi
  done
  say "flash: $KB_FREE KB free, order$ORDER"
 else
  say "flash: df gave nothing, space not checked"
 fi
 # what is on the CIC now, to go back to
 for F in $FILES; do
  rm -f "$T$F"
  OW=$W/$F
  [ -f "$OW" ] || OW=$GBK/$F
  cp "$OW" "$T$F" && cmp -s "$OW" "$T$F" || { for F in $FILES; do rm -f "$T$F"; done; refuse "NOT ENOUGH MEMORY" "copy of $F in /tmp"; return 1; }
 done
 rw || { for F in $FILES; do rm -f "$T$F"; done; refuse "FLASH NOT WRITABLE" "mount -uw"; return 1; }
 DONE=
 for F in $ORDER; do
  cmp -s "$S/$F" "$W/$F" && continue
  size_of "$S/$F"
  K=$(((${SIZE:-0} + 1023) / 1024))
  free_kb "$FLASH"
  if [ -n "$KB_FREE" ] && [ "$KB_FREE" -lt $((K + 16)) ] && [ -f "$W/$F" ]; then
   say "IN PLACE $F: $KB_FREE KB free"
   rm -f "$W/$F"
  fi
  if put_wave "$S/$F" "$W/$F"; then
   DONE="$DONE $F"
   say "WRITTEN $F"
  else
   say "WRITE_FAILED $F"
   # this one first: after a write in place it is missing
   for R in $F $DONE; do
    cmp -s "$T$R" "$W/$R" && continue
    put_wave "$T$R" "$W/$R" && say "PUT_BACK $R" || say "PUT_BACK_FAILED $R"
   done
   ro
   for F in $FILES; do rm -f "$T$F"; done
   refuse "SOUND NOT WRITTEN" "$F"
   return 1
  fi
 done
 ro
 for F in $FILES; do rm -f "$T$F"; done
 say "SET $1 written"
 return 0
}

# ORIGSRC: where this CIC's original chimes are: the backup on the hard disk (made by v1.0.1-v1.1.0, never
# overwritten), the CIC itself while none of our sounds is on it, else the stock files on the stick (the E90 and
# F10 originals are the same files)
orig_source() {
 ORIGSRC=
 if complete "$GBK"; then ORIGSRC=$GBK; say "originals: hard disk backup $GBK"; return 0; fi
 OURS=
 for F in $FILES; do
  for D in "$STK/SETS/BMW" "$STK/SETS/BMWI" "$STK/SETS/MINI" "$STK/SETS/RR" "$STK/PREV/1.0" "$STK/PREV/1.0.1"; do
   [ -f "$D/$F" ] && cmp -s "$W/$F" "$D/$F" && { OURS=1; break; }
  done
 done
 if [ -z "$OURS" ] && complete "$W"; then ORIGSRC=$W; say "originals: the CIC's own sounds"; return 0; fi
 complete "$STK/SETS/ORIG" && { ORIGSRC=$STK/SETS/ORIG; say "originals: stock files from the stick"; return 0; }
 say "originals: none found"
 return 1
}

# ---------------------------------------------------------------- the boot image (PDC)

part_size() {
 case "$1" in
 SIG4 | FF4) Z=4 ;;
 G0 | O0 | M0) Z=262140 ;;
 GR | MR) Z=x; [ -n "$HEADSZ" ] && Z=$((HEADSZ - U0SZ)) ;;
 flashit.ref) Z=13707 ;;
 *) Z=x ;;
 esac
}

# HEADSZ: the bytes of the boot image that are written, made by chmpdc for this CIC (HEAD)
head_size() {
 HEADSZ=
 H=
 [ -f "${PX}HEAD" ] && read H < "${PX}HEAD"
 case "$H" in "" | *[!0-9]*) say "no HEAD in $PX"; return 1 ;; esac
 [ "$H" -ge 524288 ] && [ "$H" -le 16777216 ] && [ $((H % U0SZ)) = 0 ] || { say "HEAD $H: not right"; return 1; }
 HEADSZ=$H
}

parts_ok() {
 head_size || return 1
 for N in "$@"; do
  part_size $N
  size_of "$PX$N"
  [ "$SIZE" = "$Z" ] || { say "part $PX$N: ${SIZE:-missing}, not $Z"; return 1; }
 done
 return 0
}

# mkhead SIG|FF X [u0]: ${T}h = the first 4 bytes, X0 and (not u0) the rest of image X (GR for G and O, MR for M)
mkhead() {
 rm -f "${T}h"
 if [ "$3" = u0 ]; then
  cat "$PX${1}4" "$PX${2}0" > "${T}h"
  Z=$U0SZ
 else
  R=GR
  [ "$2" = M ] && R=MR
  cat "$PX${1}4" "$PX${2}0" "$PX$R" > "${T}h"
  Z=$HEADSZ
 fi
 size_of "${T}h"
 [ "$SIZE" = $Z ] && return 0
 say "${T}h: ${SIZE:-missing} bytes, not $Z (memory?)"
 rm -f "${T}h"
 return 1
}

# the start of the partition is ${T}h byte for byte
same_head() {
 LASTCMP=$(cmp "$DEV" "${T}h" 2>&1)
 case "$LASTCMP" in "cmp: EOF on ${T}h") return 0 ;; esac
 return 1
}

# SG: yes (the start signature is there), no, or unknown
sig_state() {
 SG=unknown
 O=$(cmp "$DEV" "${PX}SIG4" 2>&1)
 case "$O" in
 "cmp: EOF on ${PX}SIG4") SG=yes ;;
 *" differ: char "*) SG=no ;;
 esac
 say "start signature: $SG ($O)"
}

# HS: G, O, M, none (no start signature), other (not known byte for byte) or "" (could not check)
head_state() {
 HS=
 sig_state
 case "$SG" in
 no) HS=none; return 0 ;;
 yes) ;;
 *) return 1 ;;
 esac
 HS=other
 for X in G O M; do
  mkhead SIG $X u0 || { HS=; return 1; }
  if same_head; then
   mkhead SIG $X || { HS=; return 1; }
   same_head && HS=$X
   break
  fi
 done
 rm -f "${T}h"
 [ "$HS" = other ] && say "last compare: $LASTCMP"
 say "BOOT IMAGE: $HS"
}

# an empty file without -d: nothing is erased or written, flashit only tells the flash size
probe() {
 rm -f "${T}empty"
 : > "${T}empty"
 size_of "${T}empty"
 [ "$SIZE" = 0 ] || { say "no empty file for the test"; return 1; }
 O=$("$FL" -v -p "$DEV" -a 0x400000 -f "${T}empty" 2>&1)
 RC=$?
 rm -f "${T}empty"
 say "flashit test: exit $RC: $O"
 [ $RC = 0 ] || return 1
 case "$O" in *"$FLASHSIZE"*) return 0 ;; esac
 return 1
}

# the known flashit: every byte is the one of flashit.ref, only the 4 bytes at 0x80 may differ. They are the load address
# (p_paddr) that the image builder writes for the place in the image, so they change with the CIC's software; the
# program does not use them (F10 and E90: the same program, only this address differs). cmp counts the bytes from 1.
tool_ok() {
 size_of "$1"
 [ "$SIZE" = 13707 ] || { say "$1: ${SIZE:-missing} bytes, not 13707"; return 1; }
 cmp -s "$1" "${PX}flashit.ref" && return 0
 rm -f "${T}d"
 cmp -l "$1" "${PX}flashit.ref" > "${T}d" 2>&1
 RC=$?
 ND=0
 [ $RC = 1 ] || ND=99
 while read A1 B1 C1 D1; do
  case "$A1" in
  129 | 130 | 131 | 132) [ -n "$C1" ] && [ -z "$D1" ] && ND=$((ND + 1)) || ND=99 ;;
  *) ND=99 ;;
  esac
  [ $ND -gt 4 ] && { say "$1: first other difference: $A1 $B1 $C1 $D1"; break; }
 done < "${T}d"
 rm -f "${T}d"
 [ $ND -ge 1 ] && [ $ND -le 4 ] || return 1
 say "$1: the known program, other load address"
}

# FL: flashit, the CIC's known one, as a copy in the RAM (recovery: also another one that passes the test)
get_flashit() {
 FL=
 rm -f "${T}flashit"
 if [ -f /bin/flashit ] && tool_ok /bin/flashit; then
  cp /bin/flashit "${T}flashit" && chmod 755 "${T}flashit" && cmp -s "${T}flashit" /bin/flashit || { say "copy of flashit failed"; return 1; }
  FL=${T}flashit
  probe && { say "flashit: known"; return 0; }
  FL=
  return 1
 fi
 say "/bin/flashit is not the known one"
 [ "$RECOVERY" = 1 ] || return 1
 for C in /bin/flashit /sbin/flashit /usr/bin/flashit /proc/boot/flashit; do
  [ -f "$C" ] || continue
  cp "$C" "${T}flashit" && chmod 755 "${T}flashit" || continue
  FL=${T}flashit
  probe && { say "flashit: $C (recovery)"; return 0; }
 done
 cp "${PX}flashit.ref" "${T}flashit" && chmod 755 "${T}flashit" && FL=${T}flashit && probe && { say "flashit: the known one from the stick (recovery)"; return 0; }
 FL=
 return 1
}

# write_head X [u0]: image X (u0: only its first 256 KB; the rest is the same in G and O) without, then with the signature
write_head() {
 mkhead FF $1 $2 || return 1
 say "WRITE $1 ${2:-whole} without signature"
 flush
 "$FL" -p "$DEV" -d -a 0 -f "${T}h" > "${T}out" 2>&1
 RC=$?
 say "flashit: exit $RC"
 cat "${T}out"
 say ""
 same_head || { say "compare after the write: $LASTCMP"; rm -f "${T}h" "${T}out"; return 1; }
 "$FL" -p "$DEV" -a 0 -f "${PX}SIG4" > "${T}out" 2>&1
 RC=$?
 say "signature: exit $RC"
 cat "${T}out"
 say ""
 rm -f "${T}out"
 mkhead SIG $1 $2 || return 1
 same_head || { say "compare after the signature: $LASTCMP"; rm -f "${T}h"; return 1; }
 rm -f "${T}h"
 say "BOOT IMAGE $1 WRITTEN AND CHECKED"
 return 0
}

# write_safe X MODE BACK: 3 tries of X, then 3 of BACK. 0 = X is in, 3 = BACK is in, 4 = neither
write_safe() {
 WAS=
 [ -d "$HD/pdc" ] && print -r -- "$1" > "$HD/pdc/target" && flush
 trap '' 1 2 13 15
 n=1
 while [ $n -le 3 ]; do
  say "== $1, try $n"
  write_head $1 $2 && return 0
  n=$((n + 1))
 done
 if [ -n "$3" ]; then
  [ -d "$HD/pdc" ] && print -r -- "$3" > "$HD/pdc/target" && flush
  n=1
  while [ $n -le 3 ]; do
   say "== back to $3, try $n"
   write_head $3 $2 && return 3
   n=$((n + 1))
  done
 fi
 # neither: look again (a write that the flash refused leaves the image as it was)
 head_state
 case "$HS" in
 $1) return 0 ;;
 G | O | M) [ -d "$HD/pdc" ] && print -r -- "$HS" > "$HD/pdc/target"; say "the boot image is $HS, whole and signed"; WAS=$HS; return 3 ;;
 esac
 return 4
}

# the page shows the PDC switch on (G-series) when pdcoff is not there
pdc_marker() {
 [ -d "$HB" ] || return 0
 if [ "$1" = G ]; then rm -f "$HB/pdcoff"; else : > "$HB/pdcoff"; fi
 flush
}

# switch_pdc G|O: from the Settings page, only between G and O (first 256 KB)
switch_pdc() {
 parts_ok SIG4 FF4 G0 O0 GR flashit.ref || { pdc_marker O; return 1; }
 head_state
 case "$HS" in
 $1) say "PDC $1 is on already"; pdc_marker $1; return 0 ;;
 G | O) ;;
 *) say "boot image ${HS:-unknown}: PDC not switched"; pdc_marker O; return 1 ;;
 esac
 PST=$HS
 get_flashit || { pdc_marker $PST; return 1; }
 write_safe $1 u0 $PST
 R=$?
 case $R in
 0) pdc_marker $1; say "PDC $1: done, it sounds so after the CIC has fully slept"; return 0 ;;
 3) pdc_marker ${WAS:-$PST}; say "PDC: not switched, ${WAS:-$PST} is in"; return 1 ;;
 esac
 say "PDC: BOOT IMAGE NOT RIGHT"
 return 1
}

# ---------------------------------------------------------------- stick: install / uninstall / recover

# the parts of THIS CIC: chmpdc (from the stick) reads its boot image and makes them in files (it never writes to the
# flash): M = the boot image as it is, O and G = the same with the G sounds in the start picture that this CIC never
# shows. Kept on the hard disk ($HD/pdc) and as a copy on the stick (CHIMES/CAR, for a recovery from the emergency image).
make_parts() {
 NOROOM=
 room 12000 55 || NOROOM=1
 N=$HD/pdc.new
 WV=$HD/pdcw
 rm -Rf "$N" "$WV"
 rm -f "${T}pdc"
 mkd "$HD" && mkd "$N" && mkd "$WV" || { say "no folder for the parts"; return 1; }
 for F in $WAVS; do
  gzip -dc "$STK/PDC/W/$F.gz" > "$WV/$F" || { say "PDC/W/$F.gz: damaged"; rm -Rf "$N" "$WV"; return 1; }
 done
 gzip -dc "$STK/PDC/chmpdc.gz" > "${T}pdc" && chmod 755 "${T}pdc" || { say "PDC/chmpdc.gz: damaged"; rm -Rf "$N" "$WV"; rm -f "${T}pdc"; return 1; }
 "${T}pdc" "$DEV" "$RAWDEV" "$SHOWN" "$WV" "$N"
 RC=$?
 rm -Rf "$WV"
 rm -f "${T}pdc"
 [ $RC = 0 ] || { say "chmpdc: exit $RC (nothing written to the flash)"; rm -Rf "$N"; return 1; }
 gzip -dc "$STK/PDC/flashit.ref.gz" > "$N/flashit.ref" || { say "PDC/flashit.ref.gz: damaged"; rm -Rf "$N"; return 1; }
 rm -Rf "$HD/pdc"
 mv "$N" "$HD/pdc" || { say "parts not moved"; rm -Rf "$N"; return 1; }
 flush
 parts_ok $PARTS || return 1
 save_car || { rm -Rf "$HD/pdc"; return 1; }
 say "PDC parts of this CIC: made and checked"
}

# the copy on the stick: gz, tested and compared; without it the boot flash is not written
save_car() {
 C=$STK/CAR
 rm -Rf "$C.new"
 rm -f "${T}c"
 mkd "$C.new" || { say "no CAR folder on the stick"; return 1; }
 for N in $CARP; do
  gzip -c "$HD/pdc/$N" > "$C.new/$N.gz" && gzip -t "$C.new/$N.gz" && gzip -dc "$C.new/$N.gz" > "${T}c" && cmp -s "${T}c" "$HD/pdc/$N" || { say "stick copy of $N failed"; rm -f "${T}c"; rm -Rf "$C.new"; return 1; }
 done
 rm -f "${T}c"
 rm -Rf "$C"
 mv "$C.new" "$C" || { say "stick copy not moved"; return 1; }
 flush
 say "copy of the parts on the stick: CHIMES/CAR"
}

# the copy on the stick is the one of these parts (every part unpacked and compared)
car_ok() {
 rm -f "${T}c"
 for N in $CARP; do
  [ -f "$STK/CAR/$N.gz" ] && gzip -t "$STK/CAR/$N.gz" && gzip -dc "$STK/CAR/$N.gz" > "${T}c" && cmp -s "${T}c" "$HD/pdc/$N" || { rm -f "${T}c"; say "the copy on the stick is not this CIC's ($N)"; return 1; }
 done
 rm -f "${T}c"
 return 0
}

# the parts from the stick copy (CHIMES/CAR) into folder $1 (the hard disk is empty, or the recovery)
car_parts() {
 mkd "$1" || return 1
 for N in $CARP; do
  rm -f "$1/$N"
  gzip -t "$STK/CAR/$N.gz" && gzip -dc "$STK/CAR/$N.gz" > "$1/$N" || { say "CAR/$N.gz: missing or damaged"; return 1; }
 done
 rm -f "$1/flashit.ref"
 gzip -t "$STK/PDC/flashit.ref.gz" && gzip -dc "$STK/PDC/flashit.ref.gz" > "$1/flashit.ref" || { say "PDC/flashit.ref.gz: damaged"; return 1; }
 say "parts from the stick copy CHIMES/CAR"
}
# the stick's files, before anything is written
check_stick() {
 for D in BMW BMWI MINI RR ORIG; do complete "$STK/SETS/$D" || refuse "FILES ON THE USB ARE DAMAGED" "SETS/$D" || return 1; done
 for F in $PFILES; do [ -s "$STK/PLUGIN/$F" ] || refuse "FILES ON THE USB ARE DAMAGED" "PLUGIN/$F" || return 1; done
 for F in switch.sh start.sh chm.sh; do [ -s "$STK/$F" ] || refuse "FILES ON THE USB ARE DAMAGED" "$F" || return 1; done
 for N in SIG4 FF4 flashit.ref chmpdc; do gzip -t "$STK/PDC/$N.gz" || refuse "FILES ON THE USB ARE DAMAGED" "PDC/$N.gz" || return 1; done
 for F in $WAVS; do gzip -t "$STK/PDC/W/$F.gz" || refuse "FILES ON THE USB ARE DAMAGED" "PDC/W/$F.gz" || return 1; done
 say "stick: ok"
}

# NEED: KB for the sounds that are not on the hard disk yet, 256 KB reserve (the scripts, a sound written next to the old one)
sets_need() {
 NEED=256
 for D in BMW BMWI MINI RR ORIG; do
  FROM=$STK/SETS/$D
  [ $D = ORIG ] && FROM=$ORIGSRC
  for F in $FILES; do
   size_of "$SETS/$D/$F"; O=${SIZE:-0}
   size_of "$FROM/$F"; Z=${SIZE:-0}
   [ "$O" = "$Z" ] || NEED=$((NEED + (Z + 1023) / 1024))
   [ $D = ORIG ] && [ ! -f "$GBK/$F" ] && NEED=$((NEED + (Z + 1023) / 1024))
  done
 done
 return 0
}

# the room for the whole install: the sounds, the parts of the boot image (when they are not there yet), 20 MB when DAB and
# Sirius are to be moved. Stops only when not even the sounds fit; the other parts are left out as before
check_room() {
 sets_need
 ALLNEED=$NEED
 [ "$PDCM" = keep ] || [ -s "$HD/pdc/M0" ] || ALLNEED=$((ALLNEED + 12000))
 if [ -n "$DAB" ] && [ $ALLNEED -lt 20000 ]; then
  for F in $XFILES; do [ -f "$XDIR/$F" ] && ALLNEED=20000; done
 fi
 room $ALLNEED 9 && return 0
 [ "$KB_FREE" -ge "$NEED" ] && { say "hard disk: room for the chimes only"; return 0; }
 if [ -n "$CLEANED" ]; then
  refuse "HARD DISK FULL - RESTART THE CIC, TRY AGAIN" "hard disk: $NEED KB needed, $KB_FREE KB free (only the CarPlay logs were deleted)"
 else
  refuse "HARD DISK FULL - NOTHING CHANGED" "hard disk: $NEED KB needed, $KB_FREE KB free"
 fi
 return 1
}

# the sets on the hard disk (the page switches from there)
copy_sets() {
 mkd "$HD" && mkd "$SETS" || return 1
 for D in BMW BMWI MINI RR; do
  mkd "$SETS/$D" || return 1
  for F in $FILES; do put "$STK/SETS/$D/$F" "$SETS/$D/$F" || return 1; done
 done
 mkd "$SETS/ORIG" || return 1
 for F in $FILES; do put "$ORIGSRC/$F" "$SETS/ORIG/$F" || return 1; done
 # the backup of the originals on the hard disk is made once and never replaced
 if ! complete "$GBK" && [ "$ORIGSRC" != "$GBK" ]; then
  mkd "$HDD/gng" && mkd "$GBK" && for F in $FILES; do [ -f "$GBK/$F" ] || put "$ORIGSRC/$F" "$GBK/$F"; done && say "originals saved in $GBK"
 fi
 flush
 say "sets on the hard disk: ok"
}

# The DAB and Sirius radio programs: from the flash to the hard disk ($XBK, the folder of Free Flash and DAB to HDD),
# copied, compared, only then removed. Only files of a known size (F10 and E90 software), and only when the program does
# not run (the CIC starts the DAB ones only when DAB is coded). GONE: what was removed now. Never stops the install.
free_extra() {
 GONE=
 ANY=
 for F in $XFILES; do [ -f "$XDIR/$F" ] && ANY=1; done
 [ -n "$ANY" ] || { say "DAB, SIRIUS: not in the flash, nothing to do"; return 0; }
 RUNS=$(pidin ar 2>/dev/null)
 case "$RUNS" in *HmiMain*) ;; *) say "DAB, SIRIUS: program list not readable, left alone"; return 0 ;; esac
 free_kb "$HDD"
 [ -n "$KB_FREE" ] && [ "$KB_FREE" -ge 20000 ] || { say "DAB, SIRIUS: hard disk ${KB_FREE:-?} KB free, left alone"; return 0; }
 mkd "$HDD/flash_backup" && mkd "$XBK" || { say "DAB, SIRIUS: no $XBK, left alone"; return 0; }
 L=
 for F in $XFILES; do
  [ -f "$XDIR/$F" ] || continue
  case "$F" in
  dev-dab*) case "$RUNS" in *dev-dab*) say "$F: DAB is in use, left alone"; continue ;; esac ;;
  *) case "$RUNS" in *"$F"*) say "$F: in use, left alone"; continue ;; esac ;;
  esac
  size_of "$XDIR/$F"
  case "$F:$SIZE" in
  dev-dabpnp:679136 | dev-dabpnp:671980 | dev-dabatr2740:327912 | srv-siriustuner:125280 | srv-siriustuner:122640) ;;
  *) say "$F: ${SIZE:-?} bytes, not a known one, left alone"; continue ;;
  esac
  if put "$XDIR/$F" "$XBK/$F"; then say "$F: copied to $XBK and checked"; L="$L $F"; else say "$F: copy failed, left alone"; fi
 done
 [ -n "$L" ] || return 0
 flush
 rw || { say "DAB, SIRIUS: left alone"; return 0; }
 D=
 S=
 for F in $L; do
  cmp -s "$XDIR/$F" "$XBK/$F" || { say "$F: copy not the same, left alone"; continue; }
  rm -f "$XDIR/$F"
  if [ -f "$XDIR/$F" ]; then say "$F: not removed"; continue; fi
  say "$F: removed from the flash"
  case "$F" in dev-dab*) D=1 ;; *) S=1 ;; esac
 done
 ro
 [ -n "$D" ] && GONE=DAB
 [ -n "$S" ] && GONE=${GONE:+$GONE + }SIRIUS
 free_kb "$FLASH"
 say "REMOVED: ${GONE:-nothing}, flash ${KB_FREE:-?} KB free"
 return 0
}

# the last line when the PDC sounds were not installed
last() {
 [ -n "$GONE" ] && { prog "99 $GONE REMOVED FROM THE FLASH"; sleep 4; }
 prog "$1"
}

# the Settings page: files on HBpersistence, then the plugin in the flash (the manifest last)
install_page() {
 mkd "$HB" && mkd "$HB/s" || refuse "FLASH FOLDER MISSING" "no $HB" || return 1
 put "$STK/switch.sh" "$HB/switch.sh" && chmod 755 "$HB/switch.sh" && put "$STK/start.sh" "$HB/start.sh" && chmod 755 "$HB/start.sh" || refuse "PAGE NOT INSTALLED" "$HB" || return 1
 print -r -- "$VER" > "$HB/ver"
 print -r -- 9 > "$HB/menu"
 put "$STK/chm.sh" "$HD/chm.sh" && chmod 755 "$HD/chm.sh" || refuse "PAGE NOT INSTALLED" "$HD/chm.sh" || return 1
 # space only for the files that are not there already (the page of an earlier try stays as it is)
 NEED=0
 for F in $PFILES; do cmp -s "$STK/PLUGIN/$F" "$PLUG/$F" 2>/dev/null && continue; size_of "$STK/PLUGIN/$F"; NEED=$((NEED + SIZE)); done
 free_kb "$FLASH"
 [ "$NEED" = 0 ] || [ -z "$KB_FREE" ] || [ "$KB_FREE" -ge $((NEED / 1024 + 32)) ] || refuse "NOT ENOUGH SPACE IN THE CIC FLASH" "page: $KB_FREE KB" || return 1
 rw || refuse "FLASH NOT WRITABLE" "mount -uw" || return 1
 POK=1
 mkd "$PLUG" && chmod 755 "$PLUG" || POK=
 for F in $PFILES; do
  [ -n "$POK" ] || break
  put "$STK/PLUGIN/$F" "$PLUG/$F" && chmod 555 "$PLUG/$F" || POK=
 done
 [ -n "$POK" ] || rm -f "$PLUG/Chimes.manifest"
 # the page of v1.0.1 (NBT Chimes), when it is still there: the manifest first
 if [ -f "$OLDPLUG/PopupGng.manifest" ] && grep "<name>PopupGng</name>" "$OLDPLUG/PopupGng.manifest" > /dev/null 2>&1; then
  rm -f "$OLDPLUG/PopupGng.manifest" "$OLDPLUG/PopupGng.so" "$OLDPLUG/PopupGng.xml"
  rm -Rf "$OLDPLUG"
  say "old page PopupGng removed"
 fi
 ro
 ls -l "$PLUG"
 [ -n "$POK" ] || refuse "PAGE NOT INSTALLED" "plugin copy" || return 1
 say "page: installed"
}

remove_page() {
 rw || return 1
 rm -f "$PLUG/Chimes.manifest"
 rm -f "$PLUG/Chimes.so" "$PLUG/Chimes.xml"
 rm -Rf "$PLUG"
 ro
 [ -e "$PLUG/Chimes.manifest" ] && { say "page could not be removed"; return 1; }
 rm -Rf "$HB"
 say "page removed"
}

do_install() {
 say "== INSTALL $VER (PDC $PDCM${DAB:+, DAB + Sirius off the flash})"
 prog "2 DO NOT PANIC IF IT TAKES A LITTLE LONGER"
 sleep 3
 prog "3 CHECKING THE FILES ON THE USB"
 check_stick || return 1
 [ -d "$HDD" ] || refuse "NO HARD DISK - NOTHING CHANGED" "no $HDD" || return 1
 [ -d "$W" ] || refuse "NO SOUND FOLDER ON THE CIC" "no $W" || return 1
 type cmp > /dev/null 2>&1 || refuse "CMP MISSING ON THE CIC" "cmp" || return 1
 prog "8 SAVING THE ORIGINAL SOUNDS"
 orig_source || refuse "ORIGINAL SOUNDS NOT FOUND - NOTHING CHANGED" "originals" || return 1
 check_room || return 1
 GONE=
 if [ -n "$DAB" ]; then
  prog "10 LOOKING FOR DAB + SIRIUS IN THE FLASH"
  free_extra
 else
  say "DAB, SIRIUS: left in the flash (not chosen)"
 fi
 [ -n "$GONE" ] && { prog "11 $GONE REMOVED FROM THE FLASH"; sleep 3; }
 prog "12 COPYING THE CHIMES TO THE HARD DISK"
 copy_sets || refuse "HARD DISK COPY FAILED - CHIMES NOT CHANGED" "sets" || return 1
 prog "30 SETTINGS PAGE"
 install_page || return 1
 prog "40 CHIMES"
 current_set "$SETS"
 case "$CUR" in
 bmw | bmwi | mini | rr) say "the set on the CIC is kept: $CUR" ;;
 *) apply_set bmw || return 1; CUR=bmw ;;
 esac
 set_markers $CUR
 if [ "$PDCM" = keep ]; then
  # the original PDC sounds were chosen: the boot image is only read (the G sounds of an earlier install stay)
  HS=
  parts_ok $PARTS > /dev/null && head_state
  if [ "$HS" = G ]; then
   say "PDC: original chosen, but the G sounds of an earlier install are in: not touched"
   pdc_marker G
   last "100 CHIMES INSTALLED - G PDC FROM BEFORE STAYS (UNINSTALL: ORIGINAL)"
  else
   say "PDC: original chosen, boot image not touched"
   pdc_marker O
   last "100 CHIMES INSTALLED - ORIGINAL PDC SOUNDS KEPT"
  fi
  say "INSTALLED: chimes $CUR, PDC kept"
  return 0
 fi
 prog "50 CHECKING THE BOOT IMAGE"
 # the parts of this CIC from an earlier install (hard disk, else the copy on the stick) when the boot image is
 # one of them; when it is none of them (or there are none), they are made again from the boot image
 if ! parts_ok $PARTS > /dev/null; then
  rm -Rf "$HD/pdc"
  [ -d "$STK/CAR" ] && car_parts "$HD/pdc" > /dev/null
 fi
 HS=missing
 if parts_ok $PARTS > /dev/null; then head_state; fi
 case "$HS" in
 G | O | M)
  say "parts of this CIC: ok"
  car_ok || save_car || { [ "$HS" = M ] && { pdc_marker O; last "100 CHIMES INSTALLED - PDC NOT (NO COPY ON THE USB)"; return 0; }; }
  ;;
 "") pdc_marker O; last "100 CHIMES INSTALLED - PDC NOT (BOOT IMAGE NOT CHECKED)"; return 0 ;;
 *)
  prog "55 READING THE BOOT IMAGE OF THIS CIC"
  HS=
  make_parts && head_state
  case "$HS" in
  M) ;;
  *)
   if [ -n "$NOROOM" ]; then say "no room for the PDC parts: PDC not installed"; rm -Rf "$HD/pdc"; pdc_marker O; last "100 CHIMES INSTALLED - PDC NOT (HARD DISK FULL)"; return 0; fi
   say "boot image ${HS:-not readable}: PDC not installed"; rm -Rf "$HD/pdc"; pdc_marker O; last "100 CHIMES INSTALLED - PDC NOT (BOOT IMAGE NOT SUPPORTED)"; return 0 ;;
  esac
  ;;
 esac
 PDC=
 case "$HS" in
 G | O) say "PDC sounds are in the boot image already: $HS"; PDC=$HS ;;
 M)
  [ -n "$NOMENU" ] && { say "no menu here: boot flash not written"; pdc_marker O; last "100 CHIMES INSTALLED - PDC NOT (MENU NOT SUPPORTED HERE)"; return 0; }
  get_flashit || { pdc_marker O; last "100 CHIMES INSTALLED - PDC NOT (UNKNOWN FLASH TOOL)"; return 0; }
  prog "58 WRITING THE BOOT FLASH - DO NOT SWITCH OFF"
  sleep 4
  prog "60 DO NOT SWITCH OFF - DO NOT PANIC IF IT TAKES A LITTLE LONGER"
  sleep 1
  write_safe G whole M
  case $? in
  0) PDC=G ;;
  3) pdc_marker O; last "100 CHIMES INSTALLED - PDC NOT, BOOT IMAGE AS BEFORE"; return 0 ;;
  *) refuse "BOOT FLASH NOT RIGHT - DO NOT SWITCH OFF - PLUG THE USB IN AGAIN" "boot image"; return 1 ;;
  esac
  ;;
 *)
  say "boot image ${HS:-unknown}: PDC not installed"
  pdc_marker O
  last "100 CHIMES INSTALLED - PDC NOT (BOOT IMAGE NOT SUPPORTED)"
  return 0
  ;;
 esac
 pdc_marker $PDC
 say "INSTALLED: chimes $CUR, PDC $PDC"
 if [ -n "$GONE" ]; then
  prog "100 INSTALLED - $GONE REMOVED - RESTART CIC - PDC AFTER SLEEP"
 else
  prog "100 INSTALLED - RESTART THE CIC - PDC AFTER A FULL SLEEP"
 fi
 return 0
}

do_uninstall() {
 say "== UNINSTALL $VER (PDC: ${PDCM})"
 prog "3 CHECKING THE FILES ON THE USB"
 check_stick || return 1
 [ -d "$HDD" ] || refuse "NO HARD DISK - NOTHING CHANGED" "no $HDD" || return 1
 if [ "$PDCM" = keep ]; then
  say "only the chimes: boot image not touched"
 else
 prog "10 CHECKING THE BOOT IMAGE"
 # the parts of this CIC: hard disk, else the copy on the stick; none: PDC was never installed here
 HS=nothing
 if ! parts_ok $PARTS > /dev/null; then
  rm -Rf "$HD/pdc"
  [ -d "$STK/CAR" ] && car_parts "$HD/pdc" > /dev/null
 fi
 if parts_ok $PARTS; then head_state; else say "no PDC parts of this CIC"; fi
 case "$HS" in
 G | O)
  get_flashit || refuse "UNKNOWN FLASH TOOL - NOTHING CHANGED" "flashit" || return 1
  prog "20 WRITING THE BOOT FLASH - DO NOT SWITCH OFF"
  sleep 1
  write_safe M whole $HS
  case $? in
  0) ;;
  3) refuse "BOOT IMAGE NOT CHANGED - PDC STILL G-SERIES" "M not written, $HS back"; return 1 ;;
  *) refuse "BOOT FLASH NOT RIGHT - DO NOT SWITCH OFF - PLUG THE USB IN AGAIN" "boot image"; return 1 ;;
  esac
  ;;
 M) say "the boot image is the original one already" ;;
 nothing) say "boot image not touched" ;;
 "") refuse "BOOT IMAGE COULD NOT BE CHECKED - NOTHING CHANGED" "head_state"; return 1 ;;
 *) say "boot image $HS: not ours, left alone" ;;
 esac
 fi
 prog "60 ORIGINAL CHIMES"
 orig_source || refuse "ORIGINAL SOUNDS NOT FOUND" "originals" || return 1
 mkd "$HD" && mkd "$SETS" && mkd "$SETS/ORIG" || return 1
 for F in $FILES; do put "$ORIGSRC/$F" "$SETS/ORIG/$F" || refuse "HARD DISK COPY FAILED" "ORIG" || return 1; done
 # the page first: on a full flash (an E90) its 16 KB are needed for the bigger original sounds
 prog "70 REMOVING THE SETTINGS PAGE"
 remove_page || refuse "PAGE NOT REMOVED" "page" || return 1
 prog "85 ORIGINAL CHIMES"
 apply_set orig || return 1
 if [ "$PDCM" = keep ]; then
  # the parts of this CIC stay: a later Uninstall Chimes and PDC puts the original boot image back from them
  for F in "$HD"/*; do [ "$F" = "$HD/pdc" ] || rm -Rf "$F"; done
  flush
  say "UNINSTALLED: chimes and page (boot image and $HD/pdc stay)"
  prog "100 ORIGINAL CHIMES BACK - PDC AS IT IS - REMOVE USB, RESTART CIC"
  return 0
 fi
 rm -Rf "$HD"
 flush
 say "UNINSTALLED (the originals stay in $GBK)"
 prog "100 ORIGINALS BACK - REMOVE USB, RESTART CIC - PDC AFTER SLEEP"
 return 0
}

# no start signature: the CIC runs the emergency image (or a write was cut off). The parts come from the stick
# into the RAM; the target is the one written last (hard disk), else M.
# force (FORCE.TXT): the target is M, written also when the signature is there and the image is not M (a broken one)
do_recover() {
 FORCE=
 [ "$1" = force ] && FORCE=1
 say "== RECOVER $VER${FORCE:+ FORCE (the original image M)}"
 RECOVERY=1
 PX=/tmp/chmp_
 prog "5 CHECKING THE FILES ON THE USB"
 TGT=M
 [ -z "$FORCE" ] && [ -f "$HD/pdc/target" ] && read TGT < "$HD/pdc/target"
 case "$TGT" in G | O | M) ;; *) TGT=M ;; esac
 NEEDP="SIG4 FF4 M0 MR flashit.ref"
 [ "$TGT" = M ] || NEEDP="$NEEDP ${TGT}0 GR"
 # the flash tool's reference first: the parts check below needs it (before V2.2 it came after that check, so the
 # stick's copy was never taken and the parts came from the hard disk only)
 rm -f "${PX}flashit.ref"
 gzip -t "$STK/PDC/flashit.ref.gz" && gzip -dc "$STK/PDC/flashit.ref.gz" > "${PX}flashit.ref"
 # the copy of this CIC's parts on the stick (made at the install), else the hard disk when it can be read
 for N in $CARP; do
  rm -f "$PX$N"
  gzip -t "$STK/CAR/$N.gz" && gzip -dc "$STK/CAR/$N.gz" > "$PX$N"
 done
 if ! parts_ok $NEEDP > /dev/null; then
  for N in $CARP; do
   rm -f "$PX$N"
   [ -f "$HD/pdc/$N" ] && cp "$HD/pdc/$N" "$PX$N"
  done
  say "parts: not on the stick, from the hard disk"
 fi
 parts_ok $NEEDP || { for N in $CARP flashit.ref; do rm -f "$PX$N"; done; refuse "NO COPY OF THIS CIC ON THE USB" "CHIMES/CAR"; return 1; }
 head_state
 if [ -n "$FORCE" ]; then
  case "$HS" in
  M) for N in $CARP flashit.ref; do rm -f "$PX$N"; done; say "the boot image is M already: nothing to do"; prog "100 ORIGINAL BOOT IMAGE ALREADY - REMOVE USB"; return 0 ;;
  G | O | none | other) say "FORCE: boot image $HS, the original M of this car is written" ;;
  *) for N in $CARP flashit.ref; do rm -f "$PX$N"; done; refuse "BOOT FLASH CANNOT BE READ" "recover force"; return 1 ;;
  esac
 else
  [ "$HS" = none ] || { say "the start signature is there: nothing to do"; prog "100 NOTHING TO DO"; return 0; }
 fi
 get_flashit || refuse "NO FLASH TOOL" "flashit" || return 1
 prog "30 WRITING THE BOOT FLASH - DO NOT SWITCH OFF"
 write_safe $TGT whole M
 R=$?
 for N in $CARP flashit.ref; do rm -f "$PX$N"; done
 case $R in
 0 | 3) say "RECOVERED"; prog "100 BOOT IMAGE REPAIRED - SWITCH OFF, LET IT SLEEP" ;;
 *) refuse "BOOT FLASH NOT RIGHT - TRY AGAIN" "recover"; return 1 ;;
 esac
 return 0
}

# ---------------------------------------------------------------- the Settings page

do_page() {
 case "$1" in
 on | off) say "page: PDC $1 ignored, the PDC sounds are set at the install only"; return 0 ;;
 bmw | bmwi | mini | rr | orig) KIND=set; V=$1 ;;
 *) say "page: $1 ignored"; return 0 ;;
 esac
 # the last choice wins: a later press replaces the wish, the one that holds the lock does the latest wish
 print -r -- "$V" > "${T}want_$KIND"
 lock 300 || return 1
 W2=
 [ -f "${T}want_$KIND" ] && read W2 < "${T}want_$KIND"
 [ -n "$W2" ] && V=$W2
 say "== page $KIND $V"
 if apply_set $V; then set_markers $V; else current_set "$SETS"; set_markers $CUR; fi
 rm -f "${T}flashit" "${T}h" "${T}out"
 # the wish is done: its file goes, unless a later press changed it
 W2=
 [ -f "${T}want_$KIND" ] && read W2 < "${T}want_$KIND"
 [ "$W2" = "$V" ] && rm -f "${T}want_$KIND"
 unlock
 return 0
}

main() {
 case "$1" in
 install | uninstall)
  lock 30 || exit 1
  if [ "$1" = install ]; then do_install; else do_uninstall; fi
  R=$?
  ro
  unlock
  rm -f "${T}h" "${T}out" "${T}flashit"
  exit $R
  ;;
 recover)
  do_recover "$2"
  R=$?
  rm -f "${T}h" "${T}out" "${T}flashit"
  exit $R
  ;;
 sig)
  PX=/tmp/chmp_
  rm -f "${PX}SIG4"
  gzip -t "$STK/PDC/SIG4.gz" && gzip -dc "$STK/PDC/SIG4.gz" > "${PX}SIG4" || { rm -f "${PX}SIG4"; exit 2; }
  size_of "${PX}SIG4"
  [ "$SIZE" = 4 ] || exit 2
  sig_state
  rm -f "${PX}SIG4"
  case "$SG" in yes) exit 0 ;; no) exit 1 ;; esac
  exit 2
  ;;
 page)
  # the log of the page on the hard disk, kept short
  size_of "$HD/page.txt"
  [ -n "$SIZE" ] && [ "$SIZE" -gt 65536 ] && mv -f "$HD/page.txt" "$HD/page.old"
  do_page "$2" >> "$HD/page.txt" 2>&1
  exit 0
  ;;
 esac
 say "usage: chm.sh install|uninstall|recover|sig|page ARG"
 exit 2
}

main "$@"
