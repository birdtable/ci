# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The entry has the name proofs gives. Another name is red, and so is one with a folder or a way out in it, and a folder.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  taken
  mkdir -p "$files/up" "$files/dir"
  echo more >"$files/other.json"
  echo more >"$files/up/race.json"
  pack other.zip other.json
  unpack_red other.zip "the archive of race-1 holds 'other.json"
  pack up.zip up/race.json
  unpack_red up.zip "the archive of race-1 holds 'up/race.json"
  renamed up.zip up/race.json ../race.json out.zip
  unpack_red out.zip "the archive of race-1 holds '../race.json"
  pack dir.zip dir
  unpack_red dir.zip "the archive of race-1 holds 'dir/"
  [ -z "$(find "$state/parts" -type f)" ] || fail 'a file of a refused archive was written'
}
break_file=go-lib/proof-join-unpack.sh
break_from="printf '%s\\n' \"\$file\" | cmp -s - \"\$names\" ||"
break_to='true ||'
