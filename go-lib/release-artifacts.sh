#!/usr/bin/env bash
# release-artifacts: each artifact go-release.yml reads, held to the digest its own job gave. Its page:
# docs/go-release.md, "Artifacts and their digests".
#
# The job that uploads an artifact gives the upload's artifact-digest, the SHA-256 of its zip, as a job
# output. The job that reads it downloads the zip as it is (skip-decompress: true), and this script, the
# next step, hashes that zip, compares, and only then unpacks it. What is named by $1 or STEP:
#
# one             one artifact, by its name.
# engine          the engines of engine-targets: one pass's, merged in TO, or both passes', each in
#                 TO/<artifact>/. rebuild's pass is given every engine of the run and holds each one, then puts
#                 in TO its own and, for a row the matrix says is built once ("once": true), build's.
# runner-image    each engine pass's runner image, in TO/<artifact>/.
# start           the engine of the one target TARGET, build's pass, in TO.
# install-digest  the digest line of each runner install-digest names, in TO/<artifact>/.
#
# In (environment): FROM, the folder the zips were downloaded to; TO, the folder the files go in. one:
# NAME, the artifact, and DIGEST, the digest its job gave. The others: ROWS, the job's matrix as
# release-settings.sh wrote it, and OUTPUTS, the job's outputs as JSON, where slot-<n> is what the row
# with slot n gave: "<engine digest> <runner image digest>", or an install digest's. engine: PASS,
# build, rebuild or both. start: TARGET.
# Out: one line for each artifact held; exit 1 on the first fault, naming the artifact: no digest from
# its job, one that is not a digest, an artifact that is not there, one more than the rows name, a zip
# with another digest, one that does not unpack, and one with an entry that is neither a file nor a folder.
# The files come out as download-artifact unpacks them: no mode kept, and the time they were unpacked.
# RUNNER_OS, which the runner sets: on Windows, whose Git Bash has no unzip, the system's own tar unpacks
# the zip.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob dotglob

refuse() { red "go-release: artifacts: $*"; }
again='if one job was run again by itself, run the whole release again'

# sha256_of prints the SHA-256 of file $1. By stdin: sha256sum marks a line whose path holds a backslash.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1"; else shasum -a 256 <"$1"; fi | cut -c1-64
}

# judge refuses the digest $2 its job gave for artifact $1 unless it is one.
judge() {
  [ -n "$2" ] || refuse "$1: its job gave no digest; $again"
  [[ $2 =~ ^[0-9a-f]{64}$ ]] || refuse "$1: what its job gave is not a digest, 64 characters from [0-9a-f]"
}

# only_file sets zip to the one file of folder $2, the download of artifact $1.
only_file() {
  local found=("$2"/*)
  [ "${#found[@]}" -gt 0 ] || refuse "$1: not there: the run has no such artifact"
  [ "${#found[@]}" = 1 ] || refuse "$1: its download holds ${#found[@]} files, not one zip"
  [ -f "${found[0]}" ] && [ ! -L "${found[0]}" ] || refuse "$1: its download is not one zip"
  zip=${found[0]}
}

# unpack unpacks the zip $1 into folder $2, which is not there yet.
unpack() {
  if [ "${RUNNER_OS:-}" = Windows ]; then
    # By its path: the tar on Git Bash's PATH is GNU's, which reads no zip.
    mkdir "$2" && "$(cygpath -S)/tar.exe" -xf "$(cygpath -w "$1")" -C "$(cygpath -w "$2")"
  else
    unzip -q -o "$1" -d "$2"
  fi
}

# hold compares the zip $2 of artifact $1 with the digest $3, then unpacks it into folder $4; with $4 empty it
# compares alone.
hold() {
  local got tmp said other
  tmp=$(mktemp -d) || refuse "$1: no folder to unpack in"
  # The file that is hashed is the file that is unpacked.
  if ! mv "$2" "$tmp/artifact.zip" || ! got=$(sha256_of "$tmp/artifact.zip"); then refuse "$1: its zip cannot be read"; fi
  [ "$got" = "$3" ] || refuse "$1: the zip downloaded has the digest $got, not $3, which its job gave; $again"
  if [ -z "$4" ]; then
    rm -rf "$tmp"
    echo "artifacts: $1 has the digest its job gave, $3; not used here"
    return 0
  fi
  said=$(unpack "$tmp/artifact.zip" "$tmp/files" 2>&1 </dev/null) ||
    refuse "$1: its zip does not unpack: $(printf '%s' "$said" | tr '\r\n' '  ' | cut -c1-200)"
  other=$(find "$tmp/files" ! -type f ! -type d) || refuse "$1: its files cannot be read"
  [ -z "$other" ] || refuse "$1: its zip holds an entry that is neither a file nor a folder"
  if ! find "$tmp/files" -type d -exec chmod 777 {} + || ! find "$tmp/files" -type f -exec chmod 666 {} + ||
    ! mkdir -p "$4" || ! cp -R "$tmp/files/." "$4/"; then
    refuse "$1: its files cannot be put in $4"
  fi
  rm -rf "$tmp"
  echo "artifacts: $1 has the digest its job gave, $3"
}

what=${1:-${STEP:-}}
[ -n "${FROM:-}" ] && [ -n "${TO:-}" ] || refuse "FROM and TO each name a folder"

if [ "$what" = one ]; then
  [ -n "${NAME:-}" ] || refuse "NAME names no artifact"
  judge "$NAME" "${DIGEST:-}"
  only_file "$NAME" "$FROM"
  hold "$NAME" "$zip" "$DIGEST" "$TO"
  exit 0
fi

# Each row's artifact and its slot, one "<artifact> <slot>" a line, with a third word when it is held and not
# used; field is the digest's place in the slot.
field=1 fields=1 merged=''
# shellcheck disable=SC2016 # $pass is the variable of jq.
case $what in
engine)
  fields=2
  case ${PASS:-} in
  build) merged=yes rows='.[] | select(.pass == $pass) | "engine-\(.pass)-\(.target) \(.slot)"' ;;
  rebuild) merged=yes rows='.[] | "engine-\(.pass)-\(.target) \(.slot)" + (if .pass == $pass or .once == true then "" else " unused" end)' ;;
  both) rows='.[] | "engine-\(.pass)-\(.target) \(.slot)"' ;;
  *) refuse "PASS is build, rebuild or both, not '${PASS:-}'" ;;
  esac
  ;;
runner-image) field=2 fields=2 rows='.[] | "runner-image-\(.pass)-\(.target) \(.slot)"' ;;
start) fields=2 merged=yes rows='.[] | select(.pass == "build" and .target == $target) | "engine-build-\(.target) \(.slot)"' ;;
install-digest) rows='.[] | select(.digest) | "install-digest-\(.os) \(.slot)"' ;;
*) refuse "release-artifacts.sh takes one, engine, runner-image, start or install-digest, not '$what'" ;;
esac
wanted=$(jq -r --arg pass "${PASS:-}" --arg target "${TARGET:-}" "$rows" <<<"${ROWS:-}" 2>/dev/null) || refuse "ROWS is not the matrix release-settings.sh wrote"
wanted=${wanted//$'\r'/}
[ -n "$wanted" ] || refuse "ROWS names no $what artifact"
jq -e 'type == "object"' >/dev/null 2>&1 <<<"${OUTPUTS:-}" || refuse "OUTPUTS is not the outputs of a job"

names=() digests=() folders=()
while read -r name slot unused; do
  given=$(jq -r --arg slot "slot-$slot" '.[$slot] // ""' <<<"$OUTPUTS") || refuse "$name: slot $slot cannot be read"
  given=${given//$'\r'/}
  if [ "$fields" = 2 ] && [ -n "$given" ]; then
    # Both digests or none: a slot with one alone, or a third word, is no slot.
    [[ $given =~ ^([^[:space:]]*)\ ([^[:space:]]*)$ ]] || refuse "$name: what its job gave is not two digests"
    given=${BASH_REMATCH[$field]}
  fi
  judge "$name" "$given"
  if [ -n "$unused" ]; then to=''; elif [ -n "$merged" ]; then to=$TO; else to=$TO/$name; fi
  names+=("$name") digests+=("$given") folders+=("$to")
done <<<"$wanted"

# download-artifact puts each artifact a pattern matches in a folder of its name, and a single one in
# FROM itself.
found=("$FROM"/*)
if [ "${#names[@]}" = 1 ] && [ "${#found[@]}" = 1 ] && [ -f "${found[0]}" ]; then
  only_file "${names[0]}" "$FROM"
  hold "${names[0]}" "$zip" "${digests[0]}" "${folders[0]}"
  exit 0
fi
for name in "${names[@]}"; do
  [ -d "$FROM/$name" ] || refuse "$name: not there: the run has no such artifact"
done
for f in ${found[@]+"${found[@]}"}; do
  base=${f##*/} known=''
  for name in "${names[@]}"; do [ "$base" != "$name" ] || known=yes; done
  [ -n "$known" ] || refuse "$base: one more than the $what artifacts of this run"
done
for i in "${!names[@]}"; do
  only_file "${names[$i]}" "$FROM/${names[$i]}"
  hold "${names[$i]}" "$zip" "${digests[$i]}" "${folders[$i]}"
done
