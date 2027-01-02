#!/bin/ksh
# BMW Chimes V2.5 for CIC (by dxdragos1, chime sounds from the original G-series files by KClemente).
# USB stick, encoded as copie_scr.sh. Plug the stick in after the CIC has started.
# Menu (iDrive knob): Install / Uninstall / Close. No choice in time, or no menu: nothing is done.
#   Install    the 4 chimes (the set on the CIC is kept, else BMW G-series), the page Settings > Chimes (chime set:
#              BMW G-series, BMW i, MINI, Rolls-Royce, Original) and the G-series
#              PDC sounds in the boot image (made for this CIC from its own boot image by CHIMES/PDC/chmpdc; a copy
#              of its parts stays on the stick in CHIMES/CAR, for a repair)
#   Uninstall  original boot image (PDC), original chimes, page and files removed
# UNINSTALL.TXT in the stick's root: uninstall without the menu.
# A boot image without its start signature (a boot flash write that was cut off: the CIC then starts its emergency
# image) is written again at once, without the menu.
# FORCE.TXT in the stick's root (or in CHIMES): the original boot image of this car (M, from CHIMES/CAR) is written,
# without the menu, also over an image that has its signature but is broken (V2.2). When that worked (or the original
# was there already), FORCE.TXT is deleted from the stick; after a failed repair it stays.
# The work is done by CHIMES/chm.sh (run from a copy in /tmp). Reports on the stick: CHIMES.TXT (this script and
# chm.sh, appended at every run), INSTMENU.TXT (the menu), SPLASH.TXT (the screen without the menu), CHIMES_PAGE.TXT
# (the log of the Settings page in the car).
# v1.2.0 (2026.12.30): chime sets are chosen in Settings > Chimes, not in the install menu; PDC sounds G-series /
#   original; the menu is the proven one of the Volume Popup / NBT Logo (texts only), the one of v1.1.0 did not show
#   on the F10; the log is appended (a second run overwrote the first one's); a second run while one is working does
#   nothing; the PDC parts are made on the CIC from its own boot image (any boot image chmpdc understands completely).
# V2.0: 30 s without a choice = Install (the menu picks it itself after 29 s without the knob); a menu that cannot work
#   on this CIC (it says "none ..." or ends) = chimes and page are installed with our own screen, the boot flash is not
#   written. Close = nothing.
# V2.5: room on the hard disk is checked first; only when there is not enough, the two big CarPlay logs are deleted (chm.sh).
# V2.4: own plugin number for the Settings page (CHIMES/PLUGIN/Chimes.manifest), nothing else changed.
# V2.3: the menu has three installs (G30 PDC / only chimes, no PDC / G30 PDC + DAB and Sirius off the flash; only the
#   third one moves DAB and Sirius) and two uninstalls (only chimes / chimes and PDC). FORCE.TXT is deleted after a repair that worked.
# V2.1: the PDC sounds are written to the boot image only here (install / uninstall / repair), the Settings page has
#   no PDC switch any more.
# Everything is in functions and starts in the last line: a file that was cut off does nothing.
PATH=/bin:/usr/bin:/sbin:/usr/sbin:/opt/bin:/mnt/EFS_RO/opt/bin:/mnt/EFS_RO/bin:/proc/boot
export PATH
umask 022

P=/tmp/chm_progress
M=/tmp/instmenu
CHOICE=/tmp/inst_choice
PR=/tmp/inst_progress
LOCK=/tmp/chm_scr.pid
ENG=/tmp/chm.sh
LIBS=/usr/lib:/lib:/lib/dll:/proc/boot
TITLE="BMW CHIMES V2.5"

say() {
 print -r -- "$*"
}

prog() {
 print -r -- "$*" > "$P"
}

flush() {
 sync
 return 0
}

find_stick() {
 USB=
 for C in /fs/usb0 /fs/usb1 /mnt/umass* /fs/umass* /mnt/usb0 /mnt/usb1; do
  [ -f "$C/CHIMES/chm.sh" ] && [ -f "$C/CHIMES/PLUGIN/Chimes.manifest" ] && { USB=$C; return 0; }
 done
 return 1
}

# the engine runs from the RAM, so a stick pulled out cannot cut it
get_engine() {
 rm -f "$ENG"
 cp "$USB/CHIMES/chm.sh" "$ENG" && cmp -s "$USB/CHIMES/chm.sh" "$ENG" || { say "no copy of chm.sh in /tmp"; rm -f "$ENG"; return 1; }
}

engine() {
 CHM_STICK="$USB/CHIMES" CHM_PROGRESS="$P" CHM_NOMENU="$NOMENU" CHM_PDC="$PDCM" CHM_DAB="$DAB" ksh "$ENG" "$@"
}

# the menu; A: install, uninstall or empty. MP: its pid. PDCM: g or keep, DAB: 1 = DAB + Sirius off the flash
# V2.3 menu: Install with G30 PDC Sound (Full install) (cpl, also the choice after 30 s), Install Only chimes (No PDC)
# (keep), Full install + removal of DAB and Sirius (dab), Uninstall Chimes (chm: the boot image stays as it is),
# Uninstall Chimes and PDC (both), Close (cancel)
ask() {
 A=
 PDCM=g
 DAB=
 MP=
 [ -f "$USB/INSTMENU/instmenu" ] && cp "$USB/INSTMENU/instmenu" "$M" && chmod 755 "$M" || { say "NO MENU: nothing is done"; return 1; }
 print -r -- "DONE 30" > /tmp/inst_logs
 SECONDS=0
 LD_LIBRARY_PATH=$LIBS "$M" cpl aa < /dev/null > /dev/null 2>&1 &
 MP=$!
 say "menu started, pid $MP"
 flush
 n=0
 while [ ! -s "$CHOICE" ] && kill -0 "$MP" 2>/dev/null && [ $n -lt 120 ]; do
  sleep 1
  n=$((n + 1))
  S=$SECONDS
  case "$S" in '' | *[!0-9]*) S=$n ;; esac
  [ "$S" -lt $n ] && S=$n
  LEFT=$((30 - S))
  [ $LEFT -lt 1 ] && LEFT=1
  print -r -- "DONE $LEFT" > /tmp/inst_logs.new && mv -f /tmp/inst_logs.new /tmp/inst_logs 2>/dev/null
 done
 rm -f /tmp/inst_logs /tmp/inst_logs.new
 CH=
 [ -s "$CHOICE" ] && read CH < "$CHOICE"
 say "choice: ${CH:-none} after $n s"
 case "$CH" in
 cpl | keep | dab)
  A=install
  [ "$CH" = keep ] && PDCM=keep
  [ "$CH" = dab ] && DAB=1
  print -r -- "SEG 0 100 $P $TITLE INSTALL" > "$PR"
  ;;
 chm | both)
  A=uninstall
  [ "$CH" = chm ] && PDCM=keep
  print -r -- "SEG 0 100 $P $TITLE UNINSTALL" > "$PR"
  ;;
 cancel) ;;
 *)
  # no answer: the menu does not work on this CIC. It shows its message for some seconds, then ends
  n=0
  while kill -0 "$MP" 2>/dev/null && [ $n -lt 12 ]; do sleep 1; n=$((n + 1)); done
  if kill -0 "$MP" 2>/dev/null; then kill "$MP" 2>/dev/null; sleep 2; say "menu stopped"; fi
  "$M" restore
  say "knob given back: exit $?"
  MP=
  [ -f "$USB/CHIMES/chm.sh" ] || { say "the stick is gone: nothing is done"; return 1; }
  say "the menu does not work here: automatic install without it (no boot write, DAB + Sirius stay)"
  A=install
  NOMENU=1
  ;;
 esac
}

# waits until the menu has shown the last line and ended, then gives the knob back to the iDrive
end_menu() {
 n=0
 while kill -0 "$MP" 2>/dev/null && [ $n -lt 40 ]; do sleep 1; n=$((n + 1)); done
 if kill -0 "$MP" 2>/dev/null; then kill "$MP" 2>/dev/null; sleep 2; say "menu stopped after $n s"; fi
 "$M" restore
 say "knob given back: exit $?"
}

# without the menu: our own screen with the progress
start_splash() {
 SP=
 prog "2 STARTING"
 [ -f "$USB/INSTALL/splash" ] && cp "$USB/INSTALL/splash" /tmp/chm_splash && chmod 755 /tmp/chm_splash || { say "no progress screen"; return 0; }
 LD_LIBRARY_PATH=$LIBS /tmp/chm_splash u "$P" /tmp/chm_splash.log "$1" < /dev/null > /dev/null 2>&1 &
 SP=$!
}

end_splash() {
 [ -n "$SP" ] || return 0
 sleep 15
 rm -f "$P"
 sleep 3
 [ -f /tmp/chm_splash.log ] && cp /tmp/chm_splash.log "$USB/SPLASH.TXT"
 rm -f /tmp/chm_splash /tmp/chm_splash.log
}

main() {
 # plugged in again while it is still working: leave the first one alone
 if [ -f "$LOCK" ]; then
  OLD=
  read OLD < "$LOCK"
  [ -n "$OLD" ] && kill -0 "$OLD" 2>/dev/null && exit 0
 fi
 find_stick || exit 0
 print -r -- $$ > "$LOCK"
 LOG="$USB/CHIMES.TXT"
 if print -r -- "=== BMW Chimes V2.5 for CIC by dxdragos1" >> "$LOG"; then :; else rm -f "$LOCK"; exit 1; fi
 exec >> "$LOG" 2>&1
 say "stick $USB"
 flush
 rm -f "$P" "$CHOICE" "$PR" /tmp/inst_reboot /tmp/inst_logs
 MP=
 SP=
 A=
 NOMENU=
 # the menu only knows /fs/usb0 (its log); a link in the RAM
 LINK=
 if [ "$USB" != /fs/usb0 ] && [ ! -e /fs/usb0 ]; then ln -sP "$USB" /fs/usb0 && LINK=1; fi
 [ -f /mnt/hbdebug/chm/page.txt ] && cp /mnt/hbdebug/chm/page.txt "$USB/CHIMES_PAGE.TXT"
 if get_engine; then
  engine sig
  SIG=$?
  say "signature check: $SIG"
  if [ -f "$USB/FORCE.TXT" ] || [ -f "$USB/CHIMES/FORCE.TXT" ]; then
   say "FORCE.TXT: the original boot image (M) of this car is written, no menu"
   start_splash "REPAIR BOOT IMAGE"
   engine recover force
   R=$?
   say "result: $R"
   # done (written, or the original was there already): FORCE.TXT goes, so the next run has the menu again
   if [ "$R" = 0 ]; then
    rm -f "$USB/FORCE.TXT" "$USB/CHIMES/FORCE.TXT"
    say "FORCE.TXT deleted"
   fi
   flush
   end_splash
  elif [ "$SIG" = 1 ]; then
   say "NO START SIGNATURE: the boot image is written again"
   start_splash "REPAIR BOOT IMAGE"
   engine recover
   say "result: $?"
   flush
   end_splash
  elif [ -f "$USB/UNINSTALL.TXT" ]; then
   say "UNINSTALL.TXT: no menu"
   start_splash "UNINSTALL CHIMES"
   engine uninstall
   say "result: $?"
   flush
   end_splash
  else
   ask
   say "action: ${A:-nothing}"
   flush
   case "$A" in
   install | uninstall)
    [ -n "$NOMENU" ] && start_splash "$TITLE INSTALL"
    engine $A
    say "result: $?"
    flush
    [ -n "$NOMENU" ] && end_splash
    ;;
   esac
   flush
   [ -n "$MP" ] && end_menu
  fi
 fi
 trap - 1 2 13 15
 rm -f "$M" "$P" "$CHOICE" "$PR" /tmp/inst_reboot "$ENG"
 [ -n "$LINK" ] && rm -f /fs/usb0
 say "END"
 flush
 rm -f "$LOCK"
 exit 0
}

main
