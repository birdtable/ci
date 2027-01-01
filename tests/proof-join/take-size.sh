# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# An archive is cut and refused one byte past the limit, whatever size GitHub gave for it; one at the limit is kept.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  new_archives
  head -c 10485760 /dev/zero >"$zips/most"
  served 1 "$zips/most"
  head -c 10485761 /dev/zero >"$zips/over"
  served 2 "$zips/over"
  find_run
  proven_by 900
  take
  want_exit 1
  want_says 'race-1, artifact 9001: 10485760 bytes'
  want_says 'the archive of race-2 is over the limit of 10485760 bytes'
}
break_file=go-lib/proof-join-take.sh
break_from='[ "$size" -le "$max_archive" ] ||'
break_to='true ||'
