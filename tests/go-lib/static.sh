# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# static on a pull request: gofmt reads only the domain's changed Go files, and golangci-lint reports
# only findings new since the base (lint-scope: changed); each gofmt finding is a red line of its own.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  local base
  put a.go 'package a'
  put app/b.go 'package app'
  base=$(commit_work base)
  put a.go 'package a // changed, but not in the domain'
  put app/b.go 'package app // changed'
  put app/c.go 'package app'
  commit_work head >/dev/null
  stub_cmd gofmt 'echo "gofmt $*" >>"$CALLS"; for f in "$@"; do case $f in *c.go) echo "$f" ;; esac; done'
  stub_cmd go 'echo "go $*" >>"$CALLS"'
  stub_cmd golangci-lint 'echo "golangci-lint $*" >>"$CALLS"'
  run go-lib/static.sh DOMAIN=app CI_PKGS=./app "BASE=$base" "CALLS=$work/calls"
  want_exit 1
  want_says '::error title=go-lib::static: gofmt: app/c.go'
  want_not_says 'static: gofmt: app/b.go'
  grep -qxF 'gofmt -l app/b.go app/c.go' "$work/calls" || fail "gofmt: want the domain's changed files, got '$(calls)'"
  grep -qxF "golangci-lint run --new-from-rev=$base ./app" "$work/calls" || fail "golangci-lint: want only new findings, got '$(calls)'"
  grep -qxF 'go vet ./app' "$work/calls" || fail "go vet: want ./app, got '$(calls)'"
}
break_file=go-lib/static.sh
break_from='  new=(--new-from-rev="$base")'
break_to='  new=()'
