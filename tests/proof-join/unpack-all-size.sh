# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# All files together stay within their limit: five of 20 MiB are at it, and one byte in a sixth is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  local n
  taken
  head -c 20971520 /dev/zero >"$files/race.json"
  pack most.zip race.json
  printf x >"$files/race.json"
  pack byte.zip race.json
  jq '.artifacts = [range(1; 7) | {artifact: "race-\(.)", file: "race.json"}]' "$state/proof-run.json" >"$state/new" &&
    mv "$state/new" "$state/proof-run.json"
  for n in 1 2 3 4 5; do cp "$zips/most.zip" "$state/archives/race-$n.zip"; done
  cp "$zips/byte.zip" "$state/archives/race-6.zip"
  unpack
  want_exit 1
  want_says 'race-5/race.json: 20971520 bytes'
  want_says 'race.json in the archive of race-6 is over the limit: 20971520 bytes a file, and 104857600 for all files together'
}
break_file=go-lib/proof-join-unpack.sh
break_from='all=$((all + size))'
break_to=':'
