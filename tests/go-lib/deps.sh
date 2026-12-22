# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# deps: each module's checksums, tidiness and known vulnerabilities, a red line per module and check.
check() {
  put go.mod 'module example.com/m'
  put tools/gate/go.mod 'module example.com/m/tools/gate'
  commit_work 'a library' >/dev/null
  stub_cmd go '
case "$PWD:$*" in
*/tools/gate:"mod tidy -diff") echo "+require example.com/x v1.0.0"; exit 1 ;;
*) exit 0 ;;
esac'
  stub_cmd govulncheck 'echo "govulncheck $* in $PWD"'
  run go-lib/deps.sh 'MODULES=[".","tools/gate"]'
  want_exit 1
  want_says '::error title=go-lib::deps: go mod tidy: module tools/gate: tidy would change go.mod or go.sum, as above'
  want_not_says 'deps: go mod tidy: module .:'
  want_says 'govulncheck ./... in'
  want_says 'deps: licences: not checked yet'
}
break_file=go-lib/deps.sh
break_from='|| bad "deps: go mod tidy: module $m: tidy would change go.mod or go.sum, as above"'
break_to='|| true'
