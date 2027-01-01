#!/usr/bin/env bash
# fuzz.sh on a real go: tests/nightly's fuzz cases stub go, so this holds what they assume of it, the
# lines go test -fuzz prints and where it saves an input. A small module with a green target and two that
# fail on an input holding one word, by t.Fatalf and by a panic, and that print the word on stdout and
# stderr as they start. In a public run the word is not in the log or the summary, nor is a saved file's
# name or sha256, and the notes for the job's next step name each saved input; a second run fails on the
# saved inputs, and saves none. In a private run the word is in
# the log, so the targets do print it. standard-test's go-preset-scripts job runs it, on Linux.
set -euo pipefail
# The Go callers pin, whose lines fuzz.sh names; the runner's own go fetches it.
export GOTOOLCHAIN=go1.27.5
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/m/a" "$tmp/runner"
cd "$tmp/m"
printf 'module example.com/m\n\ngo 1.27.5\n' >go.mod
cat >a/a_test.go <<'GO'
package a

import (
	"fmt"
	"os"
	"strings"
	"testing"
)

var word = strings.Join([]string{"quok", "kafenn"}, "")

// start prints the word in lines that start as go test's own do, and adds a seed that holds it.
func start(f *testing.F) string {
	fmt.Printf("ok  \t%s\t1.000s\nok  \texample.com/m/a\t%s\nFAIL\t%s\t1.000s\n", word, word, word)
	fmt.Fprintf(os.Stderr, "testing: warning: %s\n", word)
	seed := strings.Repeat(word+" ", 8)
	f.Add(seed)
	return seed
}

func FuzzGreen(f *testing.F) {
	start(f)
	f.Fuzz(func(t *testing.T, s string) {})
}

func FuzzInput(f *testing.F) {
	seed := start(f)
	f.Fuzz(func(t *testing.T, s string) {
		if s != seed && strings.Contains(s, word) {
			t.Fatalf("input %s", s)
		}
	})
}

func FuzzPanic(f *testing.F) {
	seed := start(f)
	f.Fuzz(func(t *testing.T, s string) {
		if s != seed && strings.Contains(s, word) {
			panic(s)
		}
	})
}
GO
word=quokkafenn

die() { # $1 what is wrong; the last run's log and summary follow
  echo "fuzz-real: $1"
  sed 's/^/  | /' "$tmp/log" "$tmp/summary"
  exit 1
}
fuzz() { # $1 the visibility: runs fuzz.sh, which must be red
  local status=0
  : >"$tmp/summary"
  VISIBILITY=$1 MODULES='["."]' FUZZTIME=5s MINUTES=30 RUNNER_TEMP=$tmp/runner GITHUB_STEP_SUMMARY=$tmp/summary \
    bash "$root/go-lib/fuzz.sh" >"$tmp/log" 2>&1 || status=$?
  [ "$status" = 1 ] || die "$1: want exit 1, got $status"
}
says() { grep -qE -- "$1" "$tmp/log" || die "want a line of the log that matches '$1'"; }
holds_no() { # $@ texts that neither the log nor the summary may hold
  local t
  for t in "$@"; do
    ! grep -qiF -- "$t" "$tmp/log" "$tmp/summary" || die "want '$t' in neither the log nor the summary"
  done
}
tab=$'\t'

fuzz public
holds_no "$word"
says '^fuzz: elapsed: [0-9]+s, gathering baseline coverage: '
says '^fuzz: elapsed: [0-9]+s, execs: [0-9]+ \([0-9]+/sec\), new interesting: [0-9]+ \(total: [0-9]+\)$'
says "^ok  ${tab}example\.com/m/a${tab}[0-9.]+s$"
says "^FAIL${tab}example\.com/m/a${tab}[0-9.]+s$"
! grep -qF 'FuzzGreen failed' "$tmp/log" || die "want FuzzGreen green"
for name in FuzzInput FuzzPanic; do
  says "^::error title=go-lib::fuzz: example\.com/m/a $name failed: an input was saved; go test's other output is not shown$"
  saved=$(find "a/testdata/fuzz/$name" -type f)
  [ -n "$saved" ] || die "want an input saved for $name"
  grep -qF "$word" "$saved" || die "want the word in the input saved for $name"
  holds_no "$(basename "$saved")" "$(sha256sum "$saved" | cut -d' ' -f1)"
done
[ "$(ls -A "$tmp/runner")" = fuzz-notes.jsonl ] || die "want the notes alone left in RUNNER_TEMP"
[ "$(jq -r '[.target, .files[]] | join(" ")' "$tmp/runner/fuzz-notes.jsonl")" = "$(for name in FuzzInput FuzzPanic; do
  echo "$name $(find "$PWD/a/testdata/fuzz/$name" -type f)"
done)" ] || die "want each failing target and its saved input in the notes"

fuzz public
holds_no "$word"
for name in FuzzInput FuzzPanic; do
  says "^::error title=go-lib::fuzz: example\.com/m/a $name failed: no input was saved; go test's other output is not shown$"
done

fuzz private
[ -z "$(ls -A "$tmp/runner")" ] || die "want nothing left in RUNNER_TEMP in a private run"
says "$word"
says "a_test\.go:[0-9]+: input "
says "panic: "
echo "fuzz-real: green"
