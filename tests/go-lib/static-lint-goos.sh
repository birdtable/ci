# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# lint-goos: a Linux static job runs golangci-lint once for each GOOS it lists, cgo off for all but
# linux, and a finding on one system alone is red, naming it. Empty, or on a job that is not Linux's,
# golangci-lint runs once, for the runner's own system.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  put go.mod 'module example.com/m'
  put a.go 'package a'
  commit_work head >/dev/null
  stub_cmd gofmt ':'
  stub_cmd go ':'
  stub_cmd golangci-lint 'echo "golangci-lint GOOS=${GOOS:-} CGO=${CGO_ENABLED:-} $*" >>"$CALLS"
[ "${GOOS:-}" != windows ] || [ -z "${FAIL_WINDOWS:-}" ]'

  : >"$work/calls"
  run go-lib/static.sh 'LINT_GOOS=["linux","darwin","windows"]' RUNNER_OS=Linux "CALLS=$work/calls"
  want_exit 0
  [ "$(calls)" = 'golangci-lint GOOS=linux CGO= run ./...|golangci-lint GOOS=darwin CGO=0 run ./...|golangci-lint GOOS=windows CGO=0 run ./...|' ] ||
    fail "golangci-lint: want linux, then darwin and windows with cgo off, got '$(calls)'"

  : >"$work/calls"
  run go-lib/static.sh 'LINT_GOOS=["linux","windows"]' RUNNER_OS=Linux FAIL_WINDOWS=1 "CALLS=$work/calls"
  want_exit 1
  want_says 'static: golangci-lint: module .: GOOS=windows: the findings are above'
  want_not_says 'GOOS=linux: the findings'

  : >"$work/calls"
  run go-lib/static.sh RUNNER_OS=Linux FAIL_WINDOWS=1 "CALLS=$work/calls"
  want_exit 0
  [ "$(calls)" = 'golangci-lint GOOS= CGO= run ./...|' ] || fail "golangci-lint: empty lint-goos, want one run for the runner's own system, got '$(calls)'"

  : >"$work/calls"
  run go-lib/static.sh 'LINT_GOOS=["linux","windows"]' RUNNER_OS=Windows "CALLS=$work/calls"
  want_exit 0
  want_says 'static: lint-goos is read by the Linux job of all: this job lints its own system'
  [ "$(calls)" = 'golangci-lint GOOS= CGO= run ./...|' ] || fail "golangci-lint: a Windows job, want one run for its own system, got '$(calls)'"

  run go-lib/settings.sh 'LINT_GOOS=["linux","windows"]'
  want_exit 0
  run go-lib/settings.sh 'LINT_GOOS=["linux","macos"]'
  want_exit 1
  want_says "go-lib: refused: lint-goos names 'macos', which is not a GOOS go knows"
  run go-lib/settings.sh 'LINT_GOOS=["linux","linux"]'
  want_exit 1
  want_says 'go-lib: refused: lint-goos names a GOOS twice'
  run go-lib/settings.sh 'LINT_GOOS=[]'
  want_exit 1
  want_says 'go-lib: refused: lint-goos is empty'
  run go-lib/settings.sh 'LINT_GOOS="linux"'
  want_exit 1
  want_says 'go-lib: refused: lint-goos is not a JSON list of strings'
}
break_file=go-lib/static.sh
break_from='    while IFS= read -r g; do goos_list+=("$g"); done < <(json_lines "$LINT_GOOS")'
break_to='    goos_list=('"''"')'
