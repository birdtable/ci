#!/usr/bin/env bash
# The canary's artifacts readers (canary-artifacts.yml): this head's go-lib/release-artifacts.sh over the
# artifacts of that workflow's engine job, as GitHub's own upload, job outputs and download give them, on
# Linux, macOS and Windows. The job's outputs hold the slot of each leg, the one that ended last among
# them, and nothing for the slot no leg has; each zip has the digest its leg gave; the files come out with
# the names, bytes and modes download-artifact's own unpacking gives; and another digest, or none, is red,
# as is an entry that is neither a file nor a folder.
#
# Env: ROWS, the matrix of the engine job; OUTPUTS, its outputs as JSON; ZIPS and PLAIN, folders that hold
# the same downloads, as zips and as the action unpacks them: build (engine-build-*), images
# (runner-image-*) and one (engine-rebuild-windows_amd64); RUNNER_TEMP.
set -euo pipefail
script=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)/go-lib/release-artifacts.sh
held=$RUNNER_TEMP/held
red() { echo "::error title=canary::artifacts: $*"; exit 1; }

# listing prints each file and folder under $1, once for each permission bit it has.
listing() {
  local bit
  for bit in 000 400 200 100 040 020 010 004 002 001; do
    (cd "$1" && find . -perm "-$bit" | LC_ALL=C sort | sed "s/^/$bit /")
  done
}

# same is red unless folder $1 of PLAIN and of held have the same names, bytes and modes.
same() {
  local files
  files=$(find "$PLAIN/$1" -type f | wc -l | tr -d ' ')
  [ "$files" -ge "$2" ] || red "$1: the action unpacked $files files, not $2 or more, so this proves nothing"
  diff -r "$PLAIN/$1" "$held/$1" || red "$1: other names or bytes than the action's own unpacking"
  diff <(listing "$PLAIN/$1") <(listing "$held/$1") || red "$1: other modes than the action's own unpacking"
  echo "artifacts: $1: $files files, with the names, bytes and modes of the action's own unpacking"
}

# refused is red unless the script, reading $3 over a copy of the zips in folder $2, ends red with $1 and
# puts nothing in TO.
refused() {
  local said dir
  dir=$(mktemp -d)
  cp -R "$2" "$dir/zips"
  if said=$(FROM=$dir/zips TO=$dir/files bash "$script" "$3" 2>&1); then
    red "green, and '$1' was wanted: $said"
  fi
  # Without its ::error, which would put a line of a red that was wanted on the run's page.
  said=${said//::error title=go-lib::/}
  [[ $said == *"$1"* ]] || red "red, and not by '$1': $said"
  [ ! -e "$dir/files" ] || red "files of a refused artifact were put in TO"
  echo "artifacts: refused, as it should be: $said"
}

echo "artifacts: the outputs of the engine job: $OUTPUTS"
jq -e '[to_entries[] | select(.value != "") | .key] | sort == ["slot-1", "slot-2", "slot-3", "slot-4", "slot-5"]' <<<"$OUTPUTS" >/dev/null ||
  red "the outputs are not the slots of the five legs, 1 to 5, and nothing in slot 6"
# windows_amd64's two engines have the same files, so slot 4's engine digest may be slot 3's.
jq -e '([to_entries[] | select(.value != "") | .value | split(" ")[]] | length == 10)
  and ([to_entries[] | select(.value != "") | (.value | split(" ")) as $d | if .key == "slot-4" then $d[1] else $d[] end] | length == 9 and (unique | length) == 9)' <<<"$OUTPUTS" >/dev/null ||
  red "the five slots do not hold ten digests, each its own but for the engine of slot 4"

# The refusals first: a held artifact's zip is moved away.
changed=$(jq -c '.["slot-1"] as $one | .["slot-1"] = .["slot-3"] | .["slot-3"] = $one' <<<"$OUTPUTS")
PASS=build OUTPUTS=$changed refused 'engine-build-linux_amd64: the zip downloaded has the digest' "$ZIPS/build" engine
changed=$(jq -c '.["slot-1"] = ""' <<<"$OUTPUTS")
PASS=build OUTPUTS=$changed refused 'its job gave no digest' "$ZIPS/build" engine

# A zip with an entry that is neither a file nor a folder. Its bytes are here: Windows has no zip to make it.
mkdir "$RUNNER_TEMP/entries"
base64 --decode >"$RUNNER_TEMP/entries/entries.zip" <<'ZIP'
UEsDBAoAAAAAAAAAIVwn2uw3BQAAAAUAAAAEAAAAZmlsZXRleHQKUEsDBAoAAAAAAAAAIVwQNp+MBAAAAAQAAAAEAAAAbGlua2Zp
bGVQSwECHgMKAAAAAAAAACFcJ9rsNwUAAAAFAAAABAAAAAAAAAABAAAApIEAAAAAZmlsZVBLAQIeAwoAAAAAAAAAIVwQNp+MBAAA
AAQAAAAEAAAAAAAAAAAAAADtoScAAABsaW5rUEsFBgAAAAACAAIAZAAAAE0AAAAAAA==
ZIP
NAME=entries DIGEST=0e37911441d1d3e2bde2e81ccf9a152ad672cc9831dfb32f65cfacc3324620c5 \
  refused 'entries: its zip holds an entry that is neither a file nor a folder' "$RUNNER_TEMP/entries" one

PASS=build FROM=$ZIPS/build TO=$held/build bash "$script" engine
same build 12
FROM=$ZIPS/images TO=$held/images bash "$script" runner-image
same images 5
digest=$(jq -r --argjson rows "$ROWS" '($rows[] | select(.pass == "rebuild" and .target == "windows_amd64") | .slot) as $n | .["slot-\($n)"] | split(" ")[0]' <<<"$OUTPUTS" | tr -d '\r')
NAME=engine-rebuild-windows_amd64 DIGEST=$digest FROM=$ZIPS/one TO=$held/one bash "$script" one
same one 4
