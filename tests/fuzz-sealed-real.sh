#!/usr/bin/env bash
# The sealed inputs on a real go, a real age and GitHub's own artifact store, in two jobs of standard-test:
#
#   seal   fuzzes a small module with a target that fails on an input holding one word and one that fails with
#          none, by fuzz.sh as a public run does, and seals the input with fuzz-seal.sh, twice. First by the
#          script as it is, with a public key of the real kind beside it (age's own test key, from its
#          tag/tag_test.go): the file must have the size the script holds it to. Then by a copy whose three
#          constants of the kind of key are those of a plain key, made here and used once, so that the next
#          job can open the file. Only the copy is changed: the script takes no setting for either.
#          Leaves RUNNER_TEMP/fuzz-sealed/fuzz-inputs.age and RUNNER_TEMP/test-key/key.txt, which the job uploads.
#   open   in the next job: the artifact has one size, the file opens, and holds the manifest and the input
#          with the word. The word, go's name for the input and its sha256 are not in the first job's log, nor
#          in any other artifact of the run. Reads RUNNER_TEMP/got/fuzz-inputs.age and RUNNER_TEMP/test-key/key.txt.
#
# In (environment): RUNNER_TEMP; for open also GH_TOKEN (actions: read), REPOSITORY, RUN_ID, SEAL_JOB (the
# first job's id) and ARTIFACT (the artifact's name). Linux alone.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=tests/git-env.sh
. "$root/tests/git-env.sh"
word=quokkafenn
lib=$RUNNER_TEMP/birdtable-ci/go-lib
tools=$RUNNER_TEMP/age-tools
# A plain key of age-keygen -pq, and what age writes for a full tar with it; and the artifact that holds it.
plain_length=1959 plain_sealed=8392299 artifact_bytes=8392443

die() {
  echo "fuzz-sealed-real: $1"
  exit 1
}
size_is() { # $1 a file, $2 its bytes
  [ "$(stat -c %s "$1")" = "$2" ] || die "$(basename "$1"): want $2 bytes, got $(stat -c %s "$1")"
}
get_age() { # age and age-keygen, by the script's own pins
  local version arch sum
  version=$(sed -n 's/^AGE_VERSION=//p' "$root/go-lib/fuzz-seal.sh")
  case $(uname -m) in x86_64) arch=amd64 ;; *) arch=arm64 ;; esac
  sum=$(sed -n "s/^AGE_SHA256_${arch^^}=//p" "$root/go-lib/fuzz-seal.sh")
  mkdir -p "$tools"
  curl -fsSL --retry 3 --max-time 60 -o "$tools/age.tar.gz" \
    "https://github.com/FiloSottile/age/releases/download/v$version/age-v$version-linux-$arch.tar.gz"
  echo "$sum  $tools/age.tar.gz" | sha256sum -c - >/dev/null || die "age $version for $arch has another sha256"
  tar -xzf "$tools/age.tar.gz" -C "$tools"
}
constant() { # $1 a constant of the copy, $2 its value there, $3 what it becomes
  [ "$(grep -c "^$1=" "$lib/fuzz-seal.sh")" = 1 ] || die "the script sets $1 more than once, or never"
  grep -qx "$1=$2" "$lib/fuzz-seal.sh" || die "the script's $1 is not $2"
  sed "s/^$1=$2\$/$1=$3/" "$lib/fuzz-seal.sh" >"$RUNNER_TEMP/changed.sh"
  cat "$RUNNER_TEMP/changed.sh" >"$lib/fuzz-seal.sh"
}
run_seal() { # $1 what the file must weigh
  local log
  log=$(REPOSITORY=example/m FAILED_TARGETS=$targets bash "$lib/fuzz-seal.sh" 2>&1) || die "the seal is red: $log"
  [ "$log" = "fuzz: the inputs are sealed for upload" ] || die "the seal says more than its one line"
  echo "$log"
  size_is "$RUNNER_TEMP/fuzz-sealed/fuzz-inputs.age" "$1"
  ! grep -qaF "$word" "$RUNNER_TEMP/fuzz-sealed/fuzz-inputs.age" || die "the sealed file holds the word"
}

seal() {
  local m=$RUNNER_TEMP/m status=0 public
  # The Go callers pin; the runner's own go fetches it.
  export GOTOOLCHAIN=go1.27.5
  mkdir -p "$m/a" "$lib" "$RUNNER_TEMP/test-key"
  cp -R "$root/go-lib/." "$lib/"
  cd "$m"
  printf 'module example.com/m\n\ngo 1.27.5\n' >go.mod
  cat >a/a_test.go <<'GO'
package a

import (
	"strings"
	"testing"
)

var word = strings.Join([]string{"quok", "kafenn"}, "")

func FuzzInput(f *testing.F) {
	seed := strings.Repeat(word+" ", 8)
	f.Add(seed)
	f.Fuzz(func(t *testing.T, s string) {
		if s != seed && strings.Contains(s, word) {
			t.Fatalf("input %s", s)
		}
	})
}

func FuzzSeed(f *testing.F) {
	f.Add("a")
	f.Fuzz(func(t *testing.T, s string) { t.Fatalf("seed %s", word) })
}
GO
  git init -q
  git add -A
  git -c user.name=ci -c user.email=ci@example.com commit -qm one

  : >"$RUNNER_TEMP/fuzz-output"
  VISIBILITY=public MODULES='["."]' FUZZTIME=5s MINUTES=30 GITHUB_OUTPUT=$RUNNER_TEMP/fuzz-output \
    bash "$lib/fuzz.sh" || status=$?
  [ "$status" = 1 ] || die "fuzz.sh: want exit 1, got $status"
  targets=$(sed -n 's/^failed-targets=//p' "$RUNNER_TEMP/fuzz-output" | tail -n 1)
  [ "$targets" = 2 ] || die "fuzz.sh: want 2 failed targets, got '$targets'"

  echo "the script as it is, with a public key of the real kind:"
  cp "$root/tests/fuzz-sealed/tagtest-recipient.txt" "$lib/fuzz-recipient.txt"
  run_seal "$(sed -n 's/^sealed_bytes=//p' "$root/go-lib/fuzz-seal.sh")"
  cmp -s "$root/go-lib/fuzz-seal.sh" "$lib/fuzz-seal.sh" || die "the first seal ran another script"

  echo "a copy with a plain key, made here:"
  get_age
  "$tools/age/age-keygen" -pq -o "$RUNNER_TEMP/test-key/key.txt" 2>/dev/null
  public=$("$tools/age/age-keygen" -y "$RUNNER_TEMP/test-key/key.txt")
  [ "${#public}" = "$plain_length" ] || die "the plain key: want $plain_length characters, got ${#public}"
  printf '%s\n' "$public" >"$lib/fuzz-recipient.txt"
  constant key_start age1tagpq1 age1pq1
  constant key_length 2015 "$plain_length"
  constant sealed_bytes 8392353 "$plain_sealed"
  run_seal "$plain_sealed"
}

api() { # $1 a path of the repository's API, $2 the file it is written to
  curl -fsSL --retry 3 --retry-all-errors --max-time 60 -o "$2" -H "Authorization: Bearer $GH_TOKEN" \
    -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$REPOSITORY/$1"
}
holds() { # $1 a file: whether it holds the word, go's name for the input, or its sha256
  grep -qaiF -e "$word" -e "$name" -e "$sha" "$1"
}
open() {
  local got=$RUNNER_TEMP/got/fuzz-inputs.age at=$RUNNER_TEMP/opened name sha id n=0
  mkdir -p "$at"
  size_is "$got" "$plain_sealed"
  get_age
  "$tools/age/age" -d -i "$RUNNER_TEMP/test-key/key.txt" -o "$at/plain.tar" "$got"
  size_is "$at/plain.tar" 8388608
  [ "$(tar -tf "$at/plain.tar" | tr '\n' ' ')" = 'manifest.json 0001.input ' ] || die "the tar holds other files"
  tar -xf "$at/plain.tar" -C "$at"
  jq -e '.repository == "example/m" and (.commit | test("^[0-9a-f]{40}$")) and (.inputs | length) == 2
    and (.inputs[0] | .package == "example.com/m/a" and .target == "FuzzInput" and .state == "saved" and .file == "0001.input")
    and .inputs[1] == {package: "example.com/m/a", target: "FuzzSeed", state: "no input"}' "$at/manifest.json" >/dev/null ||
    die "the manifest is another"
  grep -qF "$word" "$at/0001.input" || die "the input has not the word"
  name=$(jq -r '.inputs[0].name' "$at/manifest.json")
  sha=$(sha256sum "$at/0001.input" | cut -d' ' -f1)
  [ "${#name}" -ge 16 ] || die "go's name for the input is too short to look for"
  holds "$at/0001.input" || die "the search finds nothing in the input itself"

  api "actions/runs/$RUN_ID/artifacts?per_page=100" "$at/artifacts.json"
  [ "$(jq '.total_count == (.artifacts | length)' "$at/artifacts.json")" = true ] || die "the run has over 100 artifacts"
  jq -e --arg name "$ARTIFACT" --argjson bytes "$artifact_bytes" \
    '[.artifacts[] | select(.name == $name) | .size_in_bytes] == [$bytes]' "$at/artifacts.json" >/dev/null ||
    die "the artifact: want one of $artifact_bytes bytes, got $(jq -c --arg name "$ARTIFACT" '[.artifacts[] | select(.name == $name) | .size_in_bytes]' "$at/artifacts.json")"

  api "actions/jobs/$SEAL_JOB/logs" "$at/log"
  grep -qF 'fuzz: the inputs are sealed for upload' "$at/log" || die "that is not the first job's log"
  ! holds "$at/log" || die "the first job's log holds the word, go's name for the input or its sha256"
  while IFS= read -r id; do
    api "actions/artifacts/$id/zip" "$at/artifact.zip"
    unzip -p "$at/artifact.zip" >"$at/artifact"
    ! holds "$at/artifact" || die "artifact $id holds the word, go's name for the input or its sha256"
    unzip -l "$at/artifact.zip" >"$at/listing"
    ! grep -qiF -e "$name" -e "$sha" "$at/listing" || die "artifact $id names the input"
    n=$((n + 1))
  done < <(jq -r --arg name "$ARTIFACT" '.artifacts[] | select(.name != $name and (.expired | not)) | .id' "$at/artifacts.json")
  [ "$n" -ge 1 ] || die "no other artifact was read"
  echo "the file opens and holds the input; the first job's log and $n other artifacts do not"
}

case ${1:-} in
seal | open) "$1" ;;
*) die "want seal or open" ;;
esac
echo "fuzz-sealed-real: $1: green"
