# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A leg of the nightly's cgo scan: on its own system's runner it scans that one system with cgo on,
# without go mod verify or tidy; on any other runner it is red and scans nothing.
check() {
  mkdir -p "$work"
  stub_cmd go '[ "$*" != "env GOHOSTOS" ] || echo "$HOST"'
  stub_cmd govulncheck 'echo "govulncheck GOOS=${GOOS:-} CGO=${CGO_ENABLED:-} $*" >>"$CALLS"'

  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' 'VULN_GOOS=["darwin"]' VULN_LEG=darwin VULN_ONLY=true HOST=darwin "CALLS=$work/calls"
  want_exit 0
  [ "$(cat "$work/calls")" = 'govulncheck GOOS=darwin CGO=1 ./...' ] || fail "leg: want darwin with cgo on, got '$(cat "$work/calls")'"
  want_out vuln success

  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' 'VULN_GOOS=["windows"]' VULN_LEG=windows VULN_ONLY=true HOST=linux "CALLS=$work/calls"
  want_exit 1
  want_says "::error title=go-lib::deps: govulncheck: the leg for windows runs on a 'linux' runner, so nothing was scanned"
  [ ! -s "$work/calls" ] || fail "leg on another system: want no scan, got '$(cat "$work/calls")'"
  want_out vuln failure
}
break_file=go-lib/deps.sh
break_from='        env+=(CGO_ENABLED=1)'
break_to='        env+=(CGO_ENABLED=0)'
