# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# deps with cgo: true and vuln-goos scans nothing itself: it tidies and verifies, and is green only when
# every leg job that had a system to scan ended success. A leg that failed, was cancelled or skipped,
# or gave no result is red, naming it.
join() { # $1 deps-leg's result, $2 deps-leg-macos's
  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' 'VULN_GOOS=["linux","darwin","windows"]' VULN_CGO=true \
    "LEG_RESULT=$1" "MACOS_LEG_RESULT=$2" "CALLS=$work/calls"
}
check() {
  local r
  put go.mod 'module example.com/m'
  commit_work 'a library' >/dev/null
  stub_cmd go 'echo "go $*" >>"$CALLS"'
  stub_cmd govulncheck 'echo "govulncheck $*" >>"$CALLS"'

  join success success
  want_exit 0
  want_out vuln success
  [ "$(tr '\n' '|' <"$work/calls")" = 'go mod tidy -diff|go mod download|go mod verify|' ] || fail "join: want tidy, download and verify alone, got '$(tr '\n' '|' <"$work/calls")'"

  for r in failure cancelled skipped ''; do
    join "$r" success
    want_exit 1
    want_out vuln failure
    want_says "::error title=go-lib::deps: govulncheck: the leg job deps-leg (linux windows) ended ${r:-with no result}, not success"
    join success "$r"
    want_exit 1
    want_out vuln failure
    want_says "::error title=go-lib::deps: govulncheck: the leg job deps-leg-macos (darwin) ended ${r:-with no result}, not success"
  done

  # A system no leg job scans needs no result from it.
  run go-lib/deps.sh 'MODULES=["."]' 'VULN_GOOS=["darwin"]' VULN_CGO=true MACOS_LEG_RESULT=success LEG_RESULT=skipped "CALLS=$work/calls"
  want_exit 0
  want_out vuln success
}
break_file=go-lib/deps.sh
break_from='  if [ "$3" = success ]; then'
break_to='  if [ "$3" != failure ]; then'
