#!/bin/ksh
# Chime styles for CIC v1.1.0 by KClemente, from NBT Evo chimes v1.0.1 by dxdragos1. Encoded as copie_scr.sh; plug in after the CIC started.
# Menu (INSTMENU/instmenu, patched; from the CarPlay stick by josemalm32 / jmalm / scrypt_tokens, PolyForm Noncommercial):
#   BMW, BMW i, MINI, Rolls-Royce   the 4 sounds of GONGS/SETS/<style>   (choices bmw bmwi mini rr)
#   Original chimes                 this CIC's own sounds back           (choice both)
#   Close, or no choice in 59 s     nothing is done                      (choice cancel)
# Without menu: RESTORE.TXT in the root = originals back; CHIMES.TXT with BMW, BMW i, MINI or Rolls-Royce = that style.
# Reports on the stick: INSTALL.TXT, GONG.TXT, INSTMENU.TXT, SPLASH.TXT. The CIC is never restarted.
PATH=/bin:/usr/bin:/sbin:/usr/sbin:/opt/bin:/mnt/EFS_RO/opt/bin:/mnt/EFS_RO/bin:/proc/boot
export PATH
umask 022
USB=
for C in "${0%/*}" /fs/usb0 /fs/usb1 /fs/usb2 /mnt/umass* /fs/umass* /mnt/usb0 /mnt/usb1; do
 case "$C" in /*) ;; *) continue ;; esac # only a full path (the folder of this script, when the CIC gives one)
 [ -f "$C/INSTALL/gong.sh" ] && { USB=$C; break; }
done
[ -n "$USB" ] || exit 0
T="$USB/INSTALL"
LOG="$USB/INSTALL.TXT"
P=/tmp/gong_progress
M=/tmp/instmenu
CHOICE=/tmp/inst_choice
PR=/tmp/inst_progress
echo "Chime styles for CIC v1.1.0 by KClemente (from v1.0.1 by dxdragos1)" > "$LOG" || exit 80
exec >> "$LOG" 2>&1
date 2>/dev/null
echo "USB $USB"
flush() { /bin/sync 2>/dev/null; sync 2>/dev/null; }
prog() { echo "$*" > "$P"; }
LINK=
if [ "$USB" != /fs/usb0 ] && [ ! -e /fs/usb0 ]; then ln -sP "$USB" /fs/usb0 && LINK=1 && echo "LINK /fs/usb0 -> $USB (RAM only)"; fi
rm -f "$P" "$CHOICE" "$PR" /tmp/inst_reboot /tmp/inst_logs
MP=
SPLASH=
A=
SET=

if [ -f "$USB/RESTORE.TXT" ]; then
 A=restore
 echo "RESTORE.TXT: no menu"
elif [ -f "$USB/CHIMES.TXT" ]; then
 L=
 read L < "$USB/CHIMES.TXT"
 case "$L" in
 *[Mm][Ii][Nn][Ii]*) SET=MINI ;;
 *[Bb][Mm][Ww][Ii]* | *[Bb][Mm][Ww]?[Ii]*) SET=BMWI ;;
 *[Bb][Mm][Ww]*) SET=BMW ;;
 *[Rr][Oo][Ll][Ll][Ss]* | [Rr][Rr]*) SET=RR ;;
 esac
 [ -n "$SET" ] && A=install
 echo "CHIMES.TXT: ${SET:-not a known style, nothing done}"
elif [ -f "$USB/INSTMENU/instmenu" ] && cp "$USB/INSTMENU/instmenu" "$M" && chmod 755 "$M"; then
 # bottom right of the menu: the countdown (the menu shows "DONE <n>" of this file as "Auto install in <n>s")
 LEFT=60
 echo "DONE $LEFT" > /tmp/inst_logs
 # the shell's clock from here: the loop below takes a little more than 1 s per turn
 SECONDS=0
 LD_LIBRARY_PATH=/usr/lib:/lib:/lib/dll:/proc/boot:$LD_LIBRARY_PATH "$M" cpl aa </dev/null >/dev/null 2>&1 &
 MP=$!
 echo "MENU_STARTED pid $MP"
 flush
 n=0
 while [ ! -s "$CHOICE" ] && kill -0 "$MP" 2>/dev/null && [ $n -lt 90 ]; do
  sleep 1; n=$((n+1))
  # seconds since the menu was started; the turns of the loop (n) if the shell has no clock
  S=$SECONDS
  case "$S" in '' | *[!0-9]*) S=$n ;; esac
  [ "$S" -lt $n ] && S=$n
  LEFT=$((60 - S))
  [ $LEFT -lt 0 ] && LEFT=0
  # written next to it and renamed, so the menu never reads a half written file
  # (the CIC's mv looks for /bin/rm when the file is there, and says so, but renames it anyway: that line is not logged)
  echo "DONE $LEFT" > /tmp/inst_logs.new && mv -f /tmp/inst_logs.new /tmp/inst_logs 2>/dev/null
 done
 rm -f /tmp/inst_logs /tmp/inst_logs.new
 CH=
 [ -s "$CHOICE" ] && read CH < "$CHOICE"
 echo "CHOICE ${CH:-(the menu ended without one)} after $n s"
 if [ -z "$CH" ]; then
  # no answer from the menu (no iDrive knob on this car, or it hangs): nothing is changed
  if kill -0 "$MP" 2>/dev/null; then kill "$MP" 2>/dev/null; sleep 2; echo "MENU_STOPPED (no choice after $n s)"; fi
  CH=cancel
 fi
 case "$CH" in
 bmw) SET=BMW ;;
 bmwi) SET=BMWI ;;
 mini) SET=MINI ;;
 rr) SET=RR ;;
 both) A=restore ;;
 esac
 [ -n "$SET" ] && A=install
 # the menu shows the progress of $P from here on
 if [ "$A" = install ]; then echo "SEG 0 100 $P $SET CHIMES" > "$PR"; elif [ -n "$A" ]; then echo "SEG 0 100 $P ORIGINAL CHIMES" > "$PR"; fi
else
 echo "NO_MENU: nothing done (CHIMES.TXT chooses a style without the menu)"
fi
echo "ACTION ${A:-nothing} $SET"
flush

# no menu: our own install screen
if [ -n "$A" ] && [ -z "$MP" ]; then
 SM=i
 [ "$A" = restore ] && SM=r
 prog "2 STARTING"
 if [ -f "$T/splash" ] && cp "$T/splash" /tmp/gong_splash && chmod 755 /tmp/gong_splash; then
  LD_LIBRARY_PATH=/usr/lib:/lib:/lib/dll:/proc/boot:$LD_LIBRARY_PATH /tmp/gong_splash $SM "$P" /tmp/gong_splash.log "${SET:-ORIGINAL} CHIMES" </dev/null >/dev/null 2>&1 &
  SPLASH=1
  echo "SPLASH_STARTED"
 else
  echo "SPLASH_NOT_STARTED (the job is done anyway)"
 fi
fi

if [ -n "$A" ]; then
 prog "2 STARTING"
 flush
 GONG_SET="${SET:-BMW}" GONG_USB="$USB" GONG_PROGRESS="$P" ksh "$T/gong.sh" "$A" >> "$USB/GONG.TXT" 2>&1
 R=$?
 echo "GONG_EXIT $R"
 L=
 read L < "$P"
 echo "LAST $L"
 case "$L" in
 100*|ERR*) ;;
 *) echo "ERR STOPPED - SEE GONG.TXT" > "$P";;
 esac
 flush
fi

if [ -n "$MP" ]; then
 # the menu shows the last line, then ends by itself
 [ -n "$A" ] && sleep 8
 n=0
 while kill -0 "$MP" 2>/dev/null && [ $n -lt 40 ]; do sleep 1; n=$((n+1)); done
 if kill -0 "$MP" 2>/dev/null; then kill "$MP" 2>/dev/null; sleep 2; echo "MENU_STOPPED after $n s"; fi
 wait "$MP"
 echo "MENU_EXIT $?"
 # the menu holds the iDrive knob while it is open: always give it back to the iDrive
 "$M" restore
 echo "KNOB_RESTORE $?"
 rm -f "$M" "$CHOICE" "$PR" /tmp/inst_reboot /tmp/inst_logs
elif [ -n "$SPLASH" ]; then
 sleep 10
 rm -f "$P"
 sleep 3
 cp /tmp/gong_splash.log "$USB/SPLASH.TXT" 2>/dev/null
 rm -f /tmp/gong_splash /tmp/gong_splash.log
fi
rm -f "$P"
if [ -n "$LINK" ]; then rm -f /fs/usb0 && echo "LINK_REMOVED"; fi
echo "END"
flush
exit 0
