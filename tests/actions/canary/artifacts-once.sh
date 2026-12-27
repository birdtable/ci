#!/usr/bin/env bash
# The canary's row built once (canary-artifacts.yml's once): what go-release.yml's rebuild and check do with
# the engines on a tag, with this head's go-lib/release-artifacts.sh and go-lib/release-check.sh, over
# GitHub's own uploads, job outputs and downloads. rebuild takes build's engine for the row built once, held
# to the digest of that row's slot, and its own for each other row; check names that row, and still compares
# every other. Each planted fault is red, and for its own reason.
#
# Env: ROWS, release-settings.sh's matrix, in which darwin_arm64 is built once; OUTPUTS, the engine job's
# outputs as JSON; ZIPS, a folder with the zips of engine-* in engines and of runner-image-* in
# runner-images; RUNNER_TEMP.
set -euo pipefail
lib=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)/go-lib
work=$RUNNER_TEMP/once
mkdir "$work"
red() { echo "::error title=canary::artifacts-once: $*"; exit 1; }

# zips prints a new copy of folder $1 of ZIPS: release-artifacts.sh moves each zip away.
zips() {
  local dir
  dir=$(mktemp -d)
  cp -R "$ZIPS/$1" "$dir/zips"
  echo "$dir/zips"
}

# refused is red unless the command $2... ends red with $1 in what it says.
refused() {
  local want=$1 said
  shift
  if said=$("$@" 2>&1); then red "green, and '$want' was wanted: $said"; fi
  # Without its ::error, which would put a line of a red that was wanted on the run's page.
  said=${said//::error title=go-lib::/}
  [[ $said == *"$want"* ]] || red "red, and not by '$want': $said"
  echo "artifacts-once: refused, as it should be: $said"
}

# holds is red unless file $1 has the one line $2.
holds() {
  [ "$(cat "$1")" = "$2" ] || red "$1 holds '$(cat "$1")', not '$2'"
}

echo "artifacts-once: guard's rows: $ROWS"
jq -e '[.[] | [.pass, .target, .slot, (.once // false)]] == [["build", "linux_amd64", 1, false], ["rebuild", "linux_amd64", 2, false],
  ["build", "windows_amd64", 3, false], ["rebuild", "windows_amd64", 4, false], ["build", "darwin_arm64", 5, true]]' <<<"$ROWS" >/dev/null ||
  red "the rows are not two passes of linux_amd64 and windows_amd64, and darwin_arm64 built once"

# rebuild: its own engines, and build's for darwin_arm64.
rebuild() { # $1 the zips, $2 the outputs
  PASS=rebuild OUTPUTS=$2 FROM=$1 TO=$work/rebuild bash "$lib/release-artifacts.sh" engine
}
refused 'engine-build-darwin_arm64: the zip downloaded has the digest' rebuild "$(zips engines)" "$(jq -c '.["slot-5"] = .["slot-1"]' <<<"$OUTPUTS")"
rm -rf "$work/rebuild"
gone=$(zips engines)
rm -r "$gone/engine-build-darwin_arm64"
refused 'engine-build-darwin_arm64: not there' rebuild "$gone" "$OUTPUTS"
[ ! -e "$work/rebuild" ] || red "engines were put in TO with one of them missing"
rebuild "$(zips engines)" "$OUTPUTS"
holds "$work/rebuild/linux_amd64/engine" 'engine of rebuild linux_amd64'
holds "$work/rebuild/windows_amd64/engine" 'engine of each pass windows_amd64'
holds "$work/rebuild/darwin_arm64/engine" 'engine of build darwin_arm64'

# check: every engine and every runner image, darwin_arm64's of the build pass alone.
PASS=both FROM=$(zips engines) TO=$work/engines bash "$lib/release-artifacts.sh" engine
FROM=$(zips runner-images) TO=$work/runner-images bash "$lib/release-artifacts.sh" runner-image
holds "$work/runner-images/runner-image-build-darwin_arm64/image.txt" 'image of build darwin_arm64'
[ ! -e "$work/runner-images/runner-image-rebuild-darwin_arm64" ] || red "darwin_arm64 has a rebuild's runner image"

# The two packed builds, the same, and the notes: release-check.sh reads them after the engines.
mkdir "$work/built" "$work/rebuilt" "$work/notes"
echo 'an archive' >"$work/built/app.tar.gz"
(cd "$work/built" && sha256sum app.tar.gz >checksums.txt)
cp "$work/built/checksums.txt" "$work/rebuilt/checksums.txt"
printf '## v0.0.0\n\n- the canary\n' >"$work/notes/v0.0.0.md"
check() { # $1 the engines, $2 the matrix
  ENGINES=$1 ROWS=$2 BUILT=$work/built REBUILT=$work/rebuilt CHECKSUMS=checksums.txt ASSETS='*.tar.gz' NOTES_DIR=$work/notes \
    VERSION=v0.0.0 TAG=v0.0.0-ci-test STAGE=$work/stage GITHUB_OUTPUT=$work/output GITHUB_STEP_SUMMARY=$work/summary \
    bash "$lib/release-check.sh"
}

# linux_amd64's two passes differ, and it is built twice: red, and it alone is named.
refused 'the two builds of v0.0.0-ci-test differ in engine linux_amd64: ' check "$work/engines" "$ROWS"

# Without it: windows_amd64 is compared, and darwin_arm64 is named as built once.
rm -r "$work/engines/engine-build-linux_amd64" "$work/engines/engine-rebuild-linux_amd64"
no_linux=$(jq -c 'map(select(.target != "linux_amd64"))' <<<"$ROWS")
refused 'engine darwin_arm64: rebuild left no files' check "$work/engines" "$(jq -c 'map(del(.once))' <<<"$no_linux")"
cp -R "$work/engines" "$work/second"
cp -R "$work/second/engine-build-darwin_arm64" "$work/second/engine-rebuild-darwin_arm64"
refused 'engine darwin_arm64: said to be built once, but there is a rebuild of it' check "$work/second" "$no_linux"
rm -f "$work/summary"
said=$(check "$work/engines" "$no_linux") || red "release-check.sh is red on a row declared built once: $said"
echo "$said"
summary=$(cat "$work/summary")
for line in 'check: engine darwin_arm64: built once; the nightly dry run builds it twice' \
  'check: the two builds of v0.0.0-ci-test are the same, but say nothing of engine darwin_arm64, built once; '; do
  [[ $said == *"$line"* ]] || red "the log does not say '$line'"
  [[ $summary == *"$line"* ]] || red "the summary does not say '$line': $summary"
done
[[ $summary != *windows_amd64* ]] || red "the summary names windows_amd64, which is built twice: $summary"
echo "artifacts-once: darwin_arm64 went from its one build to the release, and is named"
