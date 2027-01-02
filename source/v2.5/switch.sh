#!/bin/ksh
# BMW Chimes V2.5 for CIC by dxdragos1. /mnt/HBpersistence/chm/switch.sh, run by Settings > Chimes:
#   switch.sh chm on|off               ignored since V2.1 (the PDC sounds are set at the install only)
#   switch.sh chm bmw|bmwi|mini|rr|orig the chime set
# The work is done by /mnt/hbdebug/chm/chm.sh (log /mnt/hbdebug/chm/page.txt); without the hard disk nothing happens.
[ "$1" = chm ] || exit 1
case "$2" in on | off) exit 0 ;; esac
[ -f /mnt/hbdebug/chm/chm.sh ] || exit 1
exec /bin/ksh /mnt/hbdebug/chm/chm.sh page "$2" < /dev/null > /dev/null 2>&1
