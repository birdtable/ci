# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# vuln-goos: deps runs govulncheck in each module once for each GOOS it lists, cgo off for all but
# linux, and a finding on one system alone is red, naming the module and the system. Empty,
# govulncheck runs once in each module, for the runner's own system.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  put go.mod 'module example.com/m'
  put tools/gate/go.mod 'module example.com/m/tools/gate'
  commit_work 'a library' >/dev/null
  stub_cmd go ':'
  stub_cmd govulncheck 'echo "govulncheck GOOS=${GOOS:-} CGO=${CGO_ENABLED:-} $* in ${PWD##*/}" >>"$CALLS"
[ "${GOOS:-}" != windows ] || [ -z "${FAIL_WINDOWS:-}" ]'

  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=[".","tools/gate"]' 'VULN_GOOS=["linux","darwin","windows"]' "CALLS=$work/calls"
  want_exit 0
  [ "$(calls)" = 'govulncheck GOOS=linux CGO= ./... in work|govulncheck GOOS=darwin CGO=0 ./... in work|govulncheck GOOS=windows CGO=0 ./... in work|govulncheck GOOS=linux CGO= ./... in gate|govulncheck GOOS=darwin CGO=0 ./... in gate|govulncheck GOOS=windows CGO=0 ./... in gate|' ] ||
    fail "govulncheck: want linux, then darwin and windows with cgo off, in each module, got '$(calls)'"
  want_out vuln success

  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' 'VULN_GOOS=["linux","windows"]' FAIL_WINDOWS=1 "CALLS=$work/calls"
  want_exit 1
  want_says '::error title=go-lib::deps: govulncheck: module .: GOOS=windows: the findings are above'
  want_not_says 'GOOS=linux: the findings'
  want_out vuln failure

  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' FAIL_WINDOWS=1 "CALLS=$work/calls"
  want_exit 0
  [ "$(calls)" = 'govulncheck GOOS= CGO= ./... in work|' ] ||
    fail "govulncheck: empty vuln-goos, want one run for the runner's own system, got '$(calls)'"

  run go-lib/settings.sh 'VULN_GOOS=["linux","windows"]'
  want_exit 0
  run go-lib/settings.sh 'VULN_GOOS=["linux","macos"]'
  want_exit 1
  want_says "go-lib: refused: vuln-goos names 'macos', which is not a GOOS go knows"
  run go-lib/settings.sh 'VULN_GOOS=["darwin","darwin"]'
  want_exit 1
  want_says 'go-lib: refused: vuln-goos names a GOOS twice'
  run go-lib/settings.sh 'VULN_GOOS=[]'
  want_exit 1
  want_says "go-lib: refused: vuln-goos is empty: leave it unset to scan the runner's own system"
  run go-lib/settings.sh 'VULN_GOOS="windows"'
  want_exit 1
  want_says 'go-lib: refused: vuln-goos is not a JSON list of strings'
}
break_file=go-lib/deps.sh
break_from='  while IFS= read -r g; do goos_list+=("$g"); done < <(json_lines "$VULN_GOOS")'
break_to='  goos_list=('"''"')'
