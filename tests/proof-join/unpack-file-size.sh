# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A file at the limit is unpacked, and one byte more is red, however small its archive is.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  taken
  head -c 20971520 /dev/zero >"$files/race.json"
  pack most.zip race.json
  cp "$zips/most.zip" "$state/archives/race-1.zip"
  unpack
  want_exit 0
  want_says 'race-1/race.json: 20971520 bytes'
  head -c 20971521 /dev/zero >"$files/race.json"
  pack over.zip race.json
  unpack_red over.zip 'race.json in the archive of race-1 is over the limit: 20971520 bytes a file'
}
break_file=go-lib/proof-join-unpack.sh
break_from='most=$max_file'
break_to=':'
