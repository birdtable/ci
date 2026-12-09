# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# lint-modules: golangci-lint reads only the modules it lists, and go vet still reads every module.
# Empty, it reads every module. The settings refuse a module that modules does not list.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  put go.mod 'module example.com/m'
  put a.go 'package a'
  put tools/gate/go.mod 'module example.com/m/tools/gate'
  put tools/gate/main.go 'package main'
  commit_work head >/dev/null
  stub_cmd gofmt ':'
  stub_cmd go 'echo "$(basename "$PWD") go $*" >>"$CALLS"'
  stub_cmd golangci-lint 'echo "$(basename "$PWD") golangci-lint $*" >>"$CALLS"'
  run go-lib/static.sh 'MODULES=[".","tools/gate"]' 'LINT_MODULES=["."]' "CALLS=$work/calls"
  want_exit 0
  want_says 'static: module tools/gate: golangci-lint left out, as lint-modules does not list it'
  grep -q '^gate go vet' "$work/calls" || fail "go vet: want tools/gate vetted, got '$(calls)'"
  grep -q '^gate golangci-lint' "$work/calls" && fail "golangci-lint: want tools/gate left out, got '$(calls)'"
  grep -q '^work golangci-lint run' "$work/calls" || fail "golangci-lint: want the root module linted, got '$(calls)'"
  : >"$work/calls"
  run go-lib/static.sh 'MODULES=[".","tools/gate"]' "CALLS=$work/calls"
  want_exit 0
  grep -q '^gate golangci-lint run' "$work/calls" || fail "golangci-lint: empty lint-modules, want every module, got '$(calls)'"

  run go-lib/settings.sh 'MODULES=["."]' 'LINT_MODULES=["tools/gate"]'
  want_exit 1
  want_says 'go-lib: refused: lint-modules names tools/gate, which modules does not list'
  run go-lib/settings.sh 'MODULES=[".","tools/gate"]' 'LINT_MODULES=["."]'
  want_exit 0
}
break_file=go-lib/static.sh
break_from='  if [ -n "${LINT_MODULES:-}" ] && ! grep -qxF -- "$m" < <(json_lines "$LINT_MODULES"); then'
break_to='  if false; then'
