#!/bin/ksh
# BMW Chimes V2.0 for CIC by dxdragos1. /mnt/HBpersistence/chm/switch.sh, run by Settings > Chimes:
#   switch.sh chm on|off               PDC sounds G-series / original (boot image, after a full sleep)
#   switch.sh chm bmw|bmwi|mini|rr|orig the chime set
# The work is done by /mnt/hbdebug/chm/chm.sh (log /mnt/hbdebug/chm/page.txt); without the hard disk nothing happens.
[ "$1" = chm ] || exit 1
[ -f /mnt/hbdebug/chm/chm.sh ] || exit 1
exec /bin/ksh /mnt/hbdebug/chm/chm.sh page "$2" < /dev/null > /dev/null 2>&1
