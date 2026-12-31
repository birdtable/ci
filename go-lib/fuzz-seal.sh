#!/usr/bin/env bash
# fuzz-seal: go-nightly.yml's fuzz job, after fuzz.sh was red on a target in a public run of birdtable's own.
# It puts the inputs go test saved into one file, encrypted to the public key in fuzz-recipient.txt, for the
# job to upload. Its page: docs/go-nightly.md, "The sealed inputs".
#
# The file is a tar: manifest.json, then each input whole as 0001.input, 0002.input and so on. The manifest
# holds the repository and commit fuzzed and, for each failing target, its package, its name, and each input's
# name and state: saved, too large (it did not fit, and is left out whole) or no input. The tar is filled with
# zeros, which a reader of a tar passes over, to 8388608 bytes, so the encrypted file has one size.
#
# The key is read from the file beside this script alone: no variable names another. It is one line of the kind
# the constants below give. age is fetched at the version and sha256 below. To move it, take the new release's
# two archives, compute their sums, and measure the encrypted size again.
#
# rules.sh holds the sha256 of this file, comments too: the page says how to compute it again.
#
# In (environment): FAILED_TARGETS, fuzz.sh's output failed-targets; REPOSITORY, the one fuzzed; and
# RUNNER_TEMP, with fuzz.sh's fuzz-notes.jsonl. Run from the caller's checkout.
# Out: RUNNER_TEMP/fuzz-sealed/fuzz-inputs.age and one line; or no such file, one line, always the same, and
# exit 1. Nothing else is shown, whatever failed.
set -uo pipefail

AGE_VERSION=1.4.0
AGE_SHA256_AMD64=63d2f666efd5456eff86c956449ecb322f2b6eb6c5a5af4714ebb318650867cd
AGE_SHA256_ARM64=2d6f8a8c3eb30f365103993601a71fce71e57eeccf6a4c43c42192f899eab436

# The kind of key: how its line starts, how long it is, and the bytes age writes for a full tar with it.
key_start=age1tagpq1
key_length=2015
sealed_bytes=8392353

full_bytes=8388608
# What the manifest may take, and the two empty blocks that end a tar.
manifest_bytes=262144
end_bytes=1024

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# The functions below run in a shell of their own under set -e: a command that fails ends it. Each test ends
# it by its own || exit 1.

bytes() { wc -c <"$1" | tr -d ' '; }

# tarred prints what a file of $1 bytes takes in a tar: a header, and its bytes in blocks of 512.
tarred() { echo $((512 + ($1 + 511) / 512 * 512)); }

# read_key sets key to the public key: the file must be one line of the one kind.
read_key() {
  [ "$(wc -l <"$here/fuzz-recipient.txt" | tr -d ' ')" = 1 ] || exit 1
  key=$(cat "$here/fuzz-recipient.txt")
  [ "${#key}" = "$key_length" ] || exit 1
  case $key in "$key_start"*) ;; *) exit 1 ;; esac
  case ${key#"$key_start"} in *[!qpzry9x8gf2tvdw0s3jn54khce6mua7l]*) exit 1 ;; esac
}

# fetch_age puts the pinned age in the folder $1.
fetch_age() {
  local arch sum got
  case $(uname -m) in
  x86_64) arch=amd64 sum=$AGE_SHA256_AMD64 ;;
  aarch64 | arm64) arch=arm64 sum=$AGE_SHA256_ARM64 ;;
  *) exit 1 ;;
  esac
  curl -fsSL --retry 2 --max-time 30 -o "$1/age.tar.gz" \
    "https://github.com/FiloSottile/age/releases/download/v$AGE_VERSION/age-v$AGE_VERSION-linux-$arch.tar.gz"
  got=$(sha256sum "$1/age.tar.gz")
  [ "${got%% *}" = "$sum" ] || exit 1
  tar -xzf "$1/age.tar.gz" -C "$1" age/age
}

# fill puts the manifest and the inputs that fit in the folder $1. A noted path that is not a regular file
# right in the target's own folder of testdata/fuzz, reached by no link, ends it.
fill() {
  local note package target file folder size room n=0 as commit want entries=$1/../entries
  commit=$(git rev-parse HEAD)
  room=$((full_bytes - end_bytes - $(tarred "$manifest_bytes")))
  : >"$entries"
  while IFS= read -r note; do
    package=$(jq -r .package <<<"$note")
    target=$(jq -r .target <<<"$note")
    if [ "$(jq '.files | length' <<<"$note")" = 0 ]; then
      jq -cn --arg package "$package" --arg target "$target" '{$package, $target, state: "no input"}' >>"$entries"
      continue
    fi
    while IFS= read -r file; do
      folder=$(cd "${file%/*}" && pwd -P)
      case $folder in */testdata/fuzz/"$target") ;; *) exit 1 ;; esac
      [ ! -L "$file" ] || exit 1
      [ -f "$file" ] || exit 1
      size=$(bytes "$file")
      if [ "$(tarred "$size")" -gt "$room" ]; then
        jq -cn --arg package "$package" --arg target "$target" --arg name "${file##*/}" \
          '{$package, $target, $name, state: "too large"}' >>"$entries"
        continue
      fi
      room=$((room - $(tarred "$size")))
      n=$((n + 1))
      as=$(printf '%04d.input' "$n")
      cat "$file" >"$1/$as"
      [ "$(bytes "$1/$as")" = "$size" ] || exit 1
      jq -cn --arg package "$package" --arg target "$target" --arg name "${file##*/}" --arg file "$as" \
        '{$package, $target, $name, state: "saved", $file}' >>"$entries"
    done < <(jq -r '.files[]' <<<"$note")
  done <"$RUNNER_TEMP/fuzz-notes.jsonl"
  # An entry for each file the notes name, and one for each note with none: a list that ended early ends it.
  want=$(jq -s 'map(.files | if length == 0 then 1 else length end) | add' "$RUNNER_TEMP/fuzz-notes.jsonl")
  [ "$(jq -s length "$entries")" = "$want" ] || exit 1
  jq -s --arg repository "$REPOSITORY" --arg commit "$commit" \
    '{$repository, $commit, inputs: .}' "$entries" >"$1/manifest.json"
  [ "$(bytes "$1/manifest.json")" -le "$manifest_bytes" ] || exit 1
}

# seal makes the file, in the work folder $1.
seal() {
  local key names
  # One note for each failing target, each of the form fuzz.sh writes.
  jq -es --arg n "$FAILED_TARGETS" 'length > 0 and ($n | tonumber) == length' "$RUNNER_TEMP/fuzz-notes.jsonl"
  jq -es 'all(.[]; (.package | type) == "string" and (.target | type) == "string")' "$RUNNER_TEMP/fuzz-notes.jsonl"
  jq -es 'all(.[]; (.files | type) == "array" and all(.files[]; type == "string"))' "$RUNNER_TEMP/fuzz-notes.jsonl"
  read_key
  fetch_age "$1"
  mkdir "$1/in"
  fill "$1/in"
  names=$(cd "$1/in" && find . -type f -name '*.input' | sed 's|^\./||' | LC_ALL=C sort)
  # shellcheck disable=SC2086 # the names are this script's own: digits and .input
  tar --format=ustar -b 1 -cf "$1/plain.tar" -C "$1/in" manifest.json $names
  [ "$(bytes "$1/plain.tar")" -le "$full_bytes" ] || exit 1
  truncate -s "$full_bytes" "$1/plain.tar"
  "$1/age/age" -e -r "$key" -o "$1/sealed" "$1/plain.tar"
  [ "$(bytes "$1/sealed")" = "$sealed_bytes" ] || exit 1
  mkdir "$RUNNER_TEMP/fuzz-sealed"
  mv "$1/sealed" "$RUNNER_TEMP/fuzz-sealed/fuzz-inputs.age"
}

if [ "${1:-}" = seal ]; then
  set -e
  seal "$2"
  exit 0
fi

refuse() {
  echo "::error title=go-lib::fuzz: the inputs could not be sealed, and none is uploaded"
  exit 1
}
[ -n "${RUNNER_TEMP:-}" ] || refuse
rm -rf "$RUNNER_TEMP/fuzz-sealed" 2>/dev/null
work=$(mktemp -d "$RUNNER_TEMP/fuzz-seal.XXXXXX" 2>/dev/null) || refuse
trap 'rm -rf "$work"' EXIT
bash "$here/fuzz-seal.sh" seal "$work" </dev/null >/dev/null 2>&1 || refuse
echo "fuzz: the inputs are sealed for upload"
