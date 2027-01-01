# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# What is no zip file is red, and so is an archive that gives a wrong number of entries, or bytes that are not the packed ones.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  taken
  echo junk >"$zips/junk.zip"
  unpack_red junk.zip 'the archive of race-1 is not a zip file that can be listed'
  echo more >"$files/race.jsox"
  pack two.zip race.json race.jsox
  perl -0777 -pe 's/(PK\x05\x06\0\0\0\0)\x02\0\x02\0/$1\x01\0\x01\0/' "$zips/two.zip" >"$zips/lies.zip"
  unpack_red lies.zip 'the archive of race-1 is not a zip file that can be listed'
  pack whole.zip -0 race.json
  renamed whole.zip 'cells of' 'sells of' bent.zip
  unpack_red bent.zip 'race.json in the archive of race-1 could not be unpacked whole'
}
break_file=go-lib/proof-join-unpack.sh
break_from='[ "${ends[0]}" = 0 ] ||'
break_to='true ||'
