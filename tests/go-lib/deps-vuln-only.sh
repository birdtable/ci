# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# vuln-only: a code pull request that touched no dependency runs govulncheck alone, without go mod
# tidy, download and verify, which a change to the dependencies runs as well.
check() {
  put go.mod 'module example.com/m'
  commit_work 'a library' >/dev/null
  stub_cmd go 'echo "go $*" >>"$CALLS"'
  stub_cmd govulncheck 'echo "govulncheck $*" >>"$CALLS"'
  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' VULN_ONLY=true "CALLS=$work/calls"
  want_exit 0
  [ "$(tr '\n' '|' <"$work/calls")" = 'govulncheck ./...|' ] || fail "vuln-only: want govulncheck alone, got '$(tr '\n' '|' <"$work/calls")'"
  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' VULN_ONLY=false "CALLS=$work/calls"
  want_exit 0
  [ "$(tr '\n' '|' <"$work/calls")" = 'go mod tidy -diff|go mod download|go mod verify|govulncheck ./...|' ] || fail "full deps: want tidy, download, verify and govulncheck, got '$(tr '\n' '|' <"$work/calls")'"
}
break_file=go-lib/deps.sh
break_from='  if [ "${VULN_ONLY:-false}" != true ]; then'
break_to='  if true; then'
