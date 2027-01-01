# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The files that came are the ones the job fetch named: one changed on the way is red, and so is a changed run record.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  handed
  held
  want_exit 0
  want_says '3 files, each with the sha256 the job fetch named'
  echo 'cells of race 3' >"$parts/race-2/race.json"
  held
  want_exit 1
  want_says "race-2/race.json came with the sha256 $(sum_of "$parts/race-2/race.json"), and the job fetch named "
  cp "$state/parts/race-2/race.json" "$parts/race-2/race.json"
  jq '.attempt = 2' "$state/parts/proof-run.json" >"$parts/proof-run.json"
  held
  want_exit 1
  want_says 'proof-run.json came with the sha256 '
}
break_file=go-lib/proof-join-parts.sh
break_from='[ "$got" = "$sum" ] ||'
break_to='true ||'
