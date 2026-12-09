# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# lint-task: the repository's task lints in place of golangci-lint, once, and is told the commit the
# findings are reported from; gofmt and go vet still run, and a red task is a red job.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  local base
  put a.go 'package a'
  base=$(commit_work base)
  put b.go 'package a'
  commit_work head >/dev/null
  stub_cmd gofmt 'echo "gofmt $*" >>"$CALLS"'
  stub_cmd go 'echo "go $*" >>"$CALLS"'
  stub_cmd golangci-lint 'echo "golangci-lint $*" >>"$CALLS"'
  stub_cmd task 'echo "task $* from=$CI_LINT_NEW_FROM_REV" >>"$CALLS"'
  run go-lib/static.sh LINT_TASK=lint "BASE=$base" "CALLS=$work/calls"
  want_exit 0
  grep -qxF "task lint from=$base" "$work/calls" || fail "task: want lint, told the base, got '$(calls)'"
  grep -qxF 'gofmt -l b.go' "$work/calls" || fail "gofmt: want it still run, got '$(calls)'"
  grep -qxF 'go vet ./...' "$work/calls" || fail "go vet: want it still run, got '$(calls)'"
  ! grep -q '^golangci-lint' "$work/calls" || fail "golangci-lint: want the task in its place, got '$(calls)'"
  : >"$work/calls"
  run go-lib/static.sh LINT_TASK=lint WHOLE=true "CALLS=$work/calls"
  grep -qxF 'task lint from=' "$work/calls" || fail "task: on a whole tree want every finding, got '$(calls)'"
  stub_cmd task 'exit 1'
  run go-lib/static.sh LINT_TASK=lint WHOLE=true "CALLS=$work/calls"
  want_exit 1
  want_says 'static: lint-task lint: the findings are above'
  run go-lib/settings.sh 'MODULES=["."]' LINT_TASK=--version
  want_exit 1
  want_says "go-lib: refused: lint-task is not a task's name"
  run go-lib/settings.sh 'MODULES=["."]' LINT_TASK=lint 'LINT_GOOS=["linux"]'
  want_exit 1
  want_says "go-lib: refused: lint-modules and lint-goos are the golangci-lint step's, which lint-task replaces"
  run go-lib/settings.sh 'MODULES=["."]' LINT_TASK=lint:ci
  want_exit 0
}
break_file=go-lib/static.sh
break_from='  [ -z "${LINT_TASK:-}" ] || continue'
break_to='  :'
