#!/bin/ksh
# NBT Evo chimes for CIC v1.0, USB stick (by dxdragos1, 2026.12.27). Encoded as copie_scr.sh; plug the stick in after the CIC has started.
# No menu: what is on the stick is what it does.
#   - default: installs the 4 new chimes (GONGS/NEW), after saving this CIC's own sounds to GONGS/BACKUP_CIC
#   - with a file RESTORE.TXT in the stick's root: puts the original sounds back
# The stick is found wherever the CIC mounts it (/fs/usb0, /mnt/umass..., ...): nothing is linked or changed for that.
# Own install screen (INSTALL/splash). Reports on the stick: INSTALL.TXT (this script), GONG.TXT (the write),
# SPLASH.TXT (the screen). The CIC is never restarted.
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
echo "NBT Evo chimes for CIC v1.0 by dxdragos1 2026.12.27" > "$LOG" || exit 80
exec >> "$LOG" 2>&1
date 2>/dev/null
echo "USB $USB"
flush() { /bin/sync 2>/dev/null; sync 2>/dev/null; }
A=install; SM=i
if [ -f "$USB/RESTORE.TXT" ]; then A=restore; SM=r; fi
echo "ACTION $A"
rm -f "$P"
echo "2 STARTING" > "$P"
if [ -f "$T/splash" ] && cp "$T/splash" /tmp/gong_splash && chmod 755 /tmp/gong_splash; then
 LD_LIBRARY_PATH=/usr/lib:/lib:/lib/dll:/proc/boot:$LD_LIBRARY_PATH /tmp/gong_splash $SM "$P" /tmp/gong_splash.log "NBT EVO CHIMES 1.0" </dev/null >/dev/null 2>&1 &
 echo "SPLASH_STARTED"
else
 echo "SPLASH_NOT_STARTED (the job is done anyway)"
fi
flush
GONG_USB="$USB" GONG_PROGRESS="$P" ksh "$T/gong.sh" "$A" >> "$USB/GONG.TXT" 2>&1
R=$?
echo "GONG_EXIT $R"
read L < "$P"
echo "LAST $L"
case "$L" in
100*|ERR*) ;;
*) echo "ERR STOPPED - SEE GONG.TXT" > "$P";;
esac
flush
sleep 10
rm -f "$P"
sleep 3
cp /tmp/gong_splash.log "$USB/SPLASH.TXT" 2>/dev/null
rm -f /tmp/gong_splash /tmp/gong_splash.log
echo "END"
flush
exit 0
