# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# An archive holds one entry. Two files are red, and so are two entries of one name, and none.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  taken
  unpack
  want_exit 0
  [ "$(cat "$state/parts/race-1/race.json")" = 'cells of race 1' ] || fail 'race-1/race.json is not the file that was packed'
  [ "$(cat "$state/parts/race-2/race.json")" = 'cells of race 2' ] || fail 'race-2/race.json is not the file that was packed'
  echo more >"$files/race.jsox"
  pack two.zip race.json race.jsox
  unpack_red two.zip 'the archive of race-1 holds 2 entries, and it is one file, race.json'
  renamed two.zip race.jsox race.json same.zip
  unpack_red same.zip 'the archive of race-1 holds 2 entries, and it is one file, race.json'
  printf 'PK\005\006\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0' >"$zips/none.zip"
  unpack_red none.zip 'the archive of race-1 '
}
break_file=go-lib/proof-join-unpack.sh
break_from='[ "$n" -eq 1 ] ||'
break_to='true ||'
