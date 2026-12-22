# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# deps: a module whose go mod download fails is red with a message of its own, never the checksum's,
# and go mod verify is not run in it. The next module is still checked, and a verify that fails there
# is red with the checksum's message.
check() {
  put go.mod 'module example.com/m'
  put tools/gate/go.mod 'module example.com/m/tools/gate'
  commit_work 'a library' >/dev/null
  stub_cmd go 'echo "go $* in ${PWD##*/}" >>"$CALLS"
case "${PWD##*/}:$*" in
"work:mod download") echo "go: example.com/x@v1.0.0: 502 Bad Gateway" >&2; exit 1 ;;
"gate:mod verify") echo "example.com/y v1.0.0: dir has been modified"; exit 1 ;;
esac'
  stub_cmd govulncheck ':'
  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=[".","tools/gate"]' "CALLS=$work/calls"
  want_exit 1
  want_says 'go: example.com/x@v1.0.0: 502 Bad Gateway'
  want_says '::error title=go-lib::deps: go mod download: module .: a module could not be fetched, so none was verified: the error is above'
  want_not_says 'deps: go mod verify: module .:'
  want_says "::error title=go-lib::deps: go mod verify: module tools/gate: a module's files differ from its checksum"
  want_not_says 'deps: go mod download: module tools/gate:'
  [ "$(tr '\n' '|' <"$work/calls")" = 'go mod tidy -diff in work|go mod download in work|go mod tidy -diff in gate|go mod download in gate|go mod verify in gate|' ] ||
    fail "want no verify after the failed download, got '$(tr '\n' '|' <"$work/calls")'"
}
break_file=go-lib/deps.sh
break_from='    if (cd "$m" && GOWORK=off go mod download); then'
break_to='    if (cd "$m" && GOWORK=off go mod download) || true; then'
