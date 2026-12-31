#!/usr/bin/env bash
# release-check: go-release.yml's check job, after build, rebuild, install and os. Its page:
# docs/go-release.md.
#
# The two builds are the same byte for byte (build's checksums file and rebuild's are the same), the
# files build made hold to that checksums file, and each asset is named in it. Then it stages what the
# publish job takes: <stage>/assets (the assets and the checksums file) and <stage>/notes.md
# (the version's change notes without their heading).
#
# In (environment): BUILT (build's files), REBUILT (rebuild's checksums file's folder), ENGINES (empty,
# or the folder of engine-<pass>-<target>/: each target's two passes are compared first), ROWS (with
# ENGINES: the engine matrix as release-settings.sh wrote it, which says what is built once and what is a Windows
# program built elsewhere), CHECKSUMS,
# ASSETS (one glob a line), NOTES_DIR, VERSION, TAG, STAGE, DRY_RUN (true: no notes), ATTEST (true: no
# file may take the signature's own name, and one signature must hold them all).
# Out: asset-count and assets (a JSON list of file names, the checksums file with them) to
# $GITHUB_OUTPUT; exit 1 on the first fault.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-release: check: $*"; }

sum256() { # $1 file -> its sha256
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi
}

# Each engine target built twice: the same files (a cgo target's binary included), or the target
# is named. ENGINES holds engine-<pass>-<target>/ for each pass and target. A target built once has no
# rebuild to compare, and ROWS declares it: a rebuild that is missing undeclared is red.
once='' elsewhere=''
if [ -n "${ENGINES:-}" ]; then
  once=$(jq -rs 'if length == 1 and (.[0] | type == "array") then [.[0][] | select(.once == true) | .target] | join(" ") else error("no matrix") end' \
    <<<"${ROWS:-}" 2>/dev/null) || refuse "ROWS is not the matrix release-settings.sh wrote"
  # A dry run starts them in its job start, whose own result says how that went.
  if [ "${DRY_RUN:-false}" != true ]; then
    elsewhere=$(jq -r '.[] | select(.elsewhere == true) | "\(.target) \(.os)"' <<<"$ROWS")
  fi
  tree_sum() { # $1 folder -> one digest of its files' names and bytes
    local f
    (cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s %s\n' "$(sum256 "$f")" "$f"; done) |
      if command -v sha256sum >/dev/null 2>&1; then sha256sum | awk '{print $1}'; else shasum -a 256 | awk '{print $1}'; fi
  }
  differ=()
  for b in "$ENGINES"/engine-build-*/; do
    [ -d "$b" ] || continue
    t=${b%/}
    t=${t##*/engine-build-}
    if [[ " $once " == *" $t "* ]]; then
      [ ! -e "$ENGINES/engine-rebuild-$t" ] || refuse "engine $t: said to be built once, but there is a rebuild of it"
      continue
    fi
    [ -d "$ENGINES/engine-rebuild-$t" ] || refuse "engine $t: rebuild left no files"
    [ "$(tree_sum "$b")" = "$(tree_sum "$ENGINES/engine-rebuild-$t")" ] || differ+=("$t")
  done
  # A target that differs is told with each pass's runner image and container, from the engine
  # job's runner-image-<pass>-<target>/image, when the two passes' records are not the same: a
  # rollout of the runner image during the run then reads as one. Records that are the same add
  # nothing to the line.
  image_of() { # $1 pass, $2 target -> "<ImageOS> <ImageVersion>, container <ref> (<id>)", or "" with no record
    local f="$RUNNER_IMAGES/runner-image-$1-$2/image" os image_version container id
    [ -f "$f" ] || return 0
    os=$(sed -n 's/^os=//p' "$f" | head -n 1)
    image_version=$(sed -n 's/^version=//p' "$f" | head -n 1)
    container=$(sed -n 's/^container=//p' "$f" | head -n 1)
    id=$(sed -n 's/^container-id=//p' "$f" | head -n 1)
    if [ -n "$container" ]; then container="container $container (${id:-no id})"; else container="no container"; fi
    printf '%s %s, %s' "${os:-unknown}" "${image_version:-unknown}" "$container"
  }
  images=
  if [ -n "${RUNNER_IMAGES:-}" ]; then
    for t in ${differ[@]+"${differ[@]}"}; do
      b=$(image_of build "$t") r=$(image_of rebuild "$t")
      if [ -z "$b" ] || [ -z "$r" ]; then
        images+="; $t: no runner-image record for$([ -n "$b" ] || printf ' build')$([ -n "$b" ] || [ -n "$r" ] || printf ' or')$([ -n "$r" ] || printf ' rebuild')"
      elif [ "$b" != "$r" ]; then
        images+="; $t: the runner images differ: build ran on $b, rebuild on $r"
      fi
    done
  fi
  [ "${#differ[@]}" -eq 0 ] ||
    refuse "the two builds of $TAG differ in engine ${differ[*]}: that target's engine-command does not build to the same bytes$images"
fi

[ -f "$BUILT/$CHECKSUMS" ] || refuse "build made no $CHECKSUMS"
[ -f "$REBUILT/$CHECKSUMS" ] || refuse "rebuild made no $CHECKSUMS"
if ! cmp -s "$BUILT/$CHECKSUMS" "$REBUILT/$CHECKSUMS"; then
  diff "$BUILT/$CHECKSUMS" "$REBUILT/$CHECKSUMS" || true
  refuse "the two builds of $TAG differ: the release does not build to the same bytes"
fi

# Every line of the checksums file names a file build made, with its sha256.
listed=()
while IFS= read -r line || [ -n "$line" ]; do
  [ -n "$line" ] || continue
  [[ $line =~ ^([0-9a-f]{64})\ [\ *](.+)$ ]] || refuse "$CHECKSUMS: '$line' is not '<sha256>  <file>'"
  want=${BASH_REMATCH[1]} name=${BASH_REMATCH[2]}
  [[ $name =~ ^[A-Za-z0-9_.+-]+$ ]] || refuse "$CHECKSUMS names '$name', not a file name"
  if [ -f "$BUILT/$name" ]; then
    [ "$(sum256 "$BUILT/$name")" = "$want" ] || refuse "$name does not hold to $CHECKSUMS"
  fi
  listed+=("$name")
done <"$BUILT/$CHECKSUMS"
[ "${#listed[@]}" -gt 0 ] || refuse "$CHECKSUMS names no file"

# The assets: each file of build's that a glob matches, each named in the checksums file.
staged=()
while IFS= read -r g || [ -n "$g" ]; do
  g=${g#"${g%%[![:space:]]*}"}
  g=${g%"${g##*[![:space:]]}"}
  [ -n "$g" ] || continue
  for f in "$BUILT"/$g; do
    [ -f "$f" ] || continue
    n=$(basename "$f")
    [ "$n" != "$CHECKSUMS" ] || continue
    grep -qxF -- "$n" <<<"$(printf '%s\n' "${listed[@]}")" || refuse "$n is not named in $CHECKSUMS"
    staged+=("$n")
  done
done <<<"$ASSETS"
[ "${#staged[@]}" -gt 0 ] || refuse "build made no asset that assets names"

notes=$NOTES_DIR/$VERSION.md
rm -rf "$STAGE"
mkdir -p "$STAGE/assets"
# A dry run has no notes: it stages the assets and the checksums alone.
if [ "${DRY_RUN:-false}" != true ]; then
  [ -f "$notes" ] || refuse "no change notes for $VERSION: $notes"
  sed '1{/^## /d;}' "$notes" | sed '/./,$!d' >"$STAGE/notes.md"
  [ -s "$STAGE/notes.md" ] || refuse "$notes holds no notes under its heading"
fi
for n in $(printf '%s\n' "${staged[@]}" | sort -u); do cp "$BUILT/$n" "$STAGE/assets/"; done
cp "$BUILT/$CHECKSUMS" "$STAGE/assets/"

count=$(find "$STAGE/assets" -type f | wc -l | tr -d ' ')
names=$(cd "$STAGE/assets" && find . -type f | sed 's|^\./||' | sort | jq -R . | jq -s -c .)
# attest: publish adds the signature to the release as attestation.json, and one attestation names 1024
# files at most. A dry run signs nothing, but says it here, before a tag does.
if [ "${ATTEST:-false}" = true ]; then
  [ ! -e "$STAGE/assets/attestation.json" ] ||
    refuse "the release has a file named attestation.json, the name attest gives the signature: name it otherwise"
  [ "$count" -le 1024 ] || refuse "the release has $count files: attest signs 1024 at most, in one attestation"
fi
out asset-count "$count"
out assets "$names"
# Both builds packed the one engine of a target built once, so their comparison says nothing of it: it is named.
same="the two builds of $TAG are the same${once:+, but say nothing of engine $once, built once}"
echo "check: $same; $count assets staged with $VERSION's notes"
summary "check: $same; $count assets: $(jq -r 'join(", ")' <<<"$names")"
for t in $once; do
  echo "check: engine $t: built once; the nightly dry run builds it twice"
  summary "check: engine $t: built once; the nightly dry run builds it twice"
done
# Nor was a Windows program built elsewhere started on Windows in this run: it is named, and what starts it.
while read -r t on; do
  [ -n "$t" ] || continue
  if is_macos "$on"; then on=macOS; else on=Linux; fi
  line="check: engine $t: built on $on, not started on Windows here; the nightly dry run starts it"
  # The dry run's Windows runner is x64.
  [ "$t" != windows_arm64 ] || line="check: engine $t: built on $on, not started on Windows here, nor in a dry run"
  echo "$line"
  summary "$line"
done <<<"$elsewhere"
