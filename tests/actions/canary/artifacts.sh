#!/usr/bin/env bash
# The canary's artifacts readers (canary-artifacts.yml): this head's go-lib/release-artifacts.sh over the
# artifacts of that workflow's engine job, as GitHub's own upload, job outputs and download give them, on
# Linux, macOS and Windows. The job's outputs hold the slot of each leg, the one that ended last among
# them, and nothing for the slot no leg has; each zip has the digest its leg gave; the files come out with
# the names, bytes and modes download-artifact's own unpacking gives; and another digest, or none, is red.
#
# Env: ROWS, the matrix of the engine job; OUTPUTS, its outputs as JSON; ZIPS and PLAIN, folders that hold
# the same downloads, as zips and as the action unpacks them: build (engine-build-*), images
# (runner-image-*) and one (engine-rebuild-beta); RUNNER_TEMP.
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

# refused is red unless the script, given the outputs $1 and a copy of the zips of build, ends red with $2.
refused() {
  local said dir
  dir=$(mktemp -d)
  cp -R "$ZIPS/build" "$dir/zips"
  if said=$(PASS=build OUTPUTS=$1 FROM=$dir/zips TO=$dir/files bash "$script" engine 2>&1); then
    red "green, and '$2' was wanted: $said"
  fi
  # Without its ::error, which would put a line of a red that was wanted on the run's page.
  said=${said//::error title=go-lib::/}
  [[ $said == *"$2"* ]] || red "red, and not by '$2': $said"
  [ ! -e "$dir/files/alpha" ] || red "a refused artifact was unpacked"
  echo "artifacts: refused, as it should be: $said"
}

echo "artifacts: the outputs of the engine job: $OUTPUTS"
jq -e '[to_entries[] | select(.value != "") | .key] | sort == ["slot-1", "slot-2", "slot-3", "slot-4"]' <<<"$OUTPUTS" >/dev/null ||
  red "the outputs are not the slots of the four legs, 1 to 4, and nothing in slot 5"
jq -e '[to_entries[] | select(.value != "") | .value | split(" ")[]] | length == 8 and (unique | length) == 8' <<<"$OUTPUTS" >/dev/null ||
  red "the four slots do not hold eight digests, each its own"

# The refusals first: a held artifact's zip is moved away.
refused "$(jq -c '.["slot-1"] as $one | .["slot-1"] = .["slot-3"] | .["slot-3"] = $one' <<<"$OUTPUTS")" 'engine-build-alpha: the zip downloaded has the digest'
refused "$(jq -c '.["slot-1"] = ""' <<<"$OUTPUTS")" 'its job gave no digest'

PASS=build FROM=$ZIPS/build TO=$held/build bash "$script" engine
same build 8
FROM=$ZIPS/images TO=$held/images bash "$script" runner-image
same images 4
digest=$(jq -r --argjson rows "$ROWS" '($rows[] | select(.pass == "rebuild" and .target == "beta") | .slot) as $n | .["slot-\($n)"] | split(" ")[0]' <<<"$OUTPUTS" | tr -d '\r')
NAME=engine-rebuild-beta DIGEST=$digest FROM=$ZIPS/one TO=$held/one bash "$script" one
same one 4
