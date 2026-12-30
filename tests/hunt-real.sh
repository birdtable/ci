#!/usr/bin/env bash
# What a hunt holds back, on a real go: the hunt-held cases of tests/go-lib stand in for go, so this holds
# what they assume of go test -json. A small module: a package with a fuzz target that fails on its stored
# seeds and an ordinary failing test beside it, a package whose target's crash ends the binary, and a
# package with no target. In a public hunt the word the targets print is in neither the log nor the
# summary, and the third package's output is. In a private one the word is in the log, so it is printed.
# standard-test's go-preset-scripts job runs it, on Linux.
set -euo pipefail
export GOTOOLCHAIN=go1.27.5
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/m/a/testdata/fuzz/FuzzInput" "$tmp/m/b" "$tmp/m/c" "$tmp/runner"
cd "$tmp/m"
word=quokkafenn
printf 'module example.com/m\n\ngo 1.27.5\n' >go.mod
printf 'go test fuzz v1\nstring("%s")\n' "$word" >"a/testdata/fuzz/FuzzInput/$word"
cat >a/a_test.go <<'GO'
package a

import (
	"fmt"
	"os"
	"strings"
	"testing"
)

var word = strings.Join([]string{"quok", "kafenn"}, "")

func FuzzInput(f *testing.F) {
	f.Add(word)
	f.Fuzz(func(t *testing.T, s string) {
		fmt.Fprintln(os.Stderr, s)
		t.Run(s, func(t *testing.T) { t.Fatalf("input %s", s) })
	})
}

func TestBeside(t *testing.T) { t.Error(word) }
GO
cat >c/c_test.go <<'GO'
package c

import (
	"strings"
	"testing"
	"time"
)

func FuzzCrash(f *testing.F) {
	f.Add(strings.Join([]string{"quok", "kafenn"}, ""))
	f.Fuzz(func(t *testing.T, s string) {
		go func() { panic(s) }()
		time.Sleep(time.Second)
	})
}
GO
cat >b/b_test.go <<'GO'
package b

import "testing"

func TestPlain(t *testing.T) { t.Error("shown-as-ever") }
GO

die() { # $1 what is wrong. The log follows in the private run alone: a public one may hold the word.
  echo "hunt-real: $1"
  [ "$visibility" != private ] || sed 's/^/  | /' "$tmp/log" "$tmp/summary"
  exit 1
}
hunt() { # $1 the visibility: runs test.sh and then test-counts, which must be red
  local status=0 code
  visibility=$1
  : >"$tmp/summary"
  : >"$tmp/output"
  HUNT_VISIBILITY=$1 CI_TEST_JSON=$tmp/e.jsonl MODULES='["."]' POLL=1 RUNNER_TEMP=$tmp/runner \
    GITHUB_OUTPUT=$tmp/output GITHUB_STEP_SUMMARY=$tmp/summary bash "$root/go-lib/test.sh" >"$tmp/log" 2>&1 || status=$?
  [ "$status" = 0 ] || die "$1: test.sh: want exit 0, got $status"
  code=$(sed -n 's/^status=//p' "$tmp/output")
  [ "$code" = 1 ] || die "$1: want go test's status 1, got $code"
  HUNT=true NAMES=true HUNT_VISIBILITY=$1 JSON=$tmp/e.jsonl EXIT_STATUS=$code EVERY_PACKAGE=false \
    GITHUB_OUTPUT=$tmp/output GITHUB_STEP_SUMMARY=$tmp/summary bash "$root/actions/test-counts/run.sh" >>"$tmp/log" 2>&1 || status=$?
  [ "$status" = 1 ] || die "$1: test-counts: want exit 1, got $status"
}
says() { grep -qF -- "$1" "$tmp/log" || die "want a line of the log that holds '$1'"; }

hunt public
! grep -qiF -- "$word" "$tmp/log" "$tmp/summary" || die "want the word in neither the log nor the summary"
says 'shown-as-ever'
says "go test -run '^(FuzzInput|TestBeside)\$' example.com/m/a"
says "go test -run '^(FuzzCrash)\$' example.com/m/c"
[ -z "$(ls -A "$tmp/runner")" ] || die "want nothing left in RUNNER_TEMP"

hunt private
says "$word"
says "input $word"
says 'panic: '
echo "hunt-real: green"
