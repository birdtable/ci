# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# lint-new-from-rev: on a whole-tree run golangci-lint reports only findings newer than the commit the
# caller names; empty, every line. A commit the checkout does not hold is red, and the settings refuse
# anything but a full sha.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  local from
  put a.go 'package a'
  from=$(commit_work from)
  put b.go 'package a'
  commit_work head >/dev/null
  stub_cmd gofmt ':'
  stub_cmd go ':'
  stub_cmd golangci-lint 'echo "golangci-lint $*" >>"$CALLS"'
  run go-lib/static.sh WHOLE=true "LINT_NEW_FROM_REV=$from" "CALLS=$work/calls"
  want_exit 0
  grep -qxF "golangci-lint run --new-from-rev=$from ./..." "$work/calls" || fail "golangci-lint: want findings new since the named commit, got '$(calls)'"
  : >"$work/calls"
  run go-lib/static.sh WHOLE=true "CALLS=$work/calls"
  grep -qxF 'golangci-lint run ./...' "$work/calls" || fail "golangci-lint: empty, want every line, got '$(calls)'"
  run go-lib/static.sh WHOLE=true LINT_NEW_FROM_REV=0123456789012345678901234567890123456789 "CALLS=$work/calls"
  want_exit 1
  want_says 'static: lint-new-from-rev: this checkout holds no commit 0123456789012345678901234567890123456789'
  run go-lib/settings.sh 'MODULES=["."]' LINT_NEW_FROM_REV=main
  want_exit 1
  want_says 'go-lib: refused: lint-new-from-rev is not a full commit sha'
}
break_file=go-lib/static.sh
break_from='  new=(--new-from-rev="$LINT_NEW_FROM_REV")'
break_to='  new=()'
