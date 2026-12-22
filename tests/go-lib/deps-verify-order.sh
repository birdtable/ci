# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# deps, in each module: go mod tidy -diff, then go mod download, then go mod verify. The download
# repairs go.sum in place, so a tidy after it passes over a fault the commit holds; and verify passes
# over a module that is not in the cache. The stub does both, as go does. download and verify run with
# GOWORK=off, since a workspace's download fetches its whole module graph.
check() {
  put go.mod 'module example.com/m'
  put tools/gate/go.mod 'module example.com/m/tools/gate'
  commit_work 'a library' >/dev/null
  stub_cmd go 'echo "go $* GOWORK=${GOWORK:-}" >>"$CALLS"
case "$*" in
"mod tidy -diff") [ -e repaired ] || { echo "+example.com/x v1.0.0 h1:x="; exit 1; } ;;
"mod download") : >repaired ;;
"mod verify") [ -e repaired ] || echo "all modules verified, and none was there" ;;
esac'
  stub_cmd govulncheck ':'
  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=[".","tools/gate"]' "CALLS=$work/calls"
  want_exit 1
  want_says '::error title=go-lib::deps: go mod tidy: module .: tidy would change go.mod or go.sum, as above'
  want_says '::error title=go-lib::deps: go mod tidy: module tools/gate: tidy would change go.mod or go.sum, as above'
  want_not_says 'none was there'
  local one='go mod tidy -diff GOWORK=|go mod download GOWORK=off|go mod verify GOWORK=off|'
  [ "$(tr '\n' '|' <"$work/calls")" = "$one$one" ] ||
    fail "each module: want tidy, download, verify, got '$(tr '\n' '|' <"$work/calls")'"
}
break_file=go-lib/deps.sh
break_from='    (cd "$m" && go mod tidy -diff) || bad "deps: go mod tidy: module $m: tidy would change go.mod or go.sum, as above"
    if (cd "$m" && GOWORK=off go mod download); then
      (cd "$m" && GOWORK=off go mod verify) ||
        bad "deps: go mod verify: module $m: a module'"'"'s files differ from its checksum"
'
break_to='    (cd "$m" && go mod verify) || bad "deps: go mod verify: module $m: a module'"'"'s files differ from its checksum"
    (cd "$m" && go mod tidy -diff) || bad "deps: go mod tidy: module $m: tidy would change go.mod or go.sum, as above"
    if true; then
      true
'
