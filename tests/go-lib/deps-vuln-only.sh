# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# vuln-only: a code pull request that touched no dependency runs govulncheck alone, without go mod
# verify and go mod tidy, which a change to the dependencies runs as well.
check() {
  mkdir -p "$work"
  stub_cmd go 'echo "go $*" >>"$CALLS"'
  stub_cmd govulncheck 'echo "govulncheck $*" >>"$CALLS"'
  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' VULN_ONLY=true "CALLS=$work/calls"
  want_exit 0
  [ "$(tr '\n' '|' <"$work/calls")" = 'govulncheck ./...|' ] || fail "vuln-only: want govulncheck alone, got '$(tr '\n' '|' <"$work/calls")'"
  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' VULN_ONLY=false "CALLS=$work/calls"
  want_exit 0
  [ "$(tr '\n' '|' <"$work/calls")" = 'go mod verify|go mod tidy -diff|govulncheck ./...|' ] || fail "full deps: want verify, tidy and govulncheck, got '$(tr '\n' '|' <"$work/calls")'"
}
break_file=go-lib/deps.sh
break_from='  if [ "${VULN_ONLY:-false}" != true ]; then'
break_to='  if true; then'
