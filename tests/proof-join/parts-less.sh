# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A named file that did not come is red, and so is a link in its place, or in place of its folder.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  handed
  mv "$parts/race-2/race.json" "$parts/../kept"
  held
  want_exit 1
  want_says 'race-2/race.json is not among the files that came'
  ln -s ../../kept "$parts/race-2/race.json"
  held
  want_exit 1
  want_says 'race-2/race.json is not among the files that came'
  aside "$parts/race-2"
  ln -s race-1 "$parts/race-2"
  held
  want_exit 1
  want_says 'race-2/race.json is not among the files that came'
}
break_file=go-lib/proof-join-parts.sh
break_from='if [ ! -f "$PARTS/$path" ] || [ -L "$PARTS/$path" ]; then'
break_to='if false; then'
