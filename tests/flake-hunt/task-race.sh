# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# race with task is refused: go-lib runs no go test there to pass -race to.
check() {
  run go-lib/flake-hunt.sh TASK=list COUNT=100 RACE=true
  want_exit 1
  want_says 'go-flake-hunt: refused: race is set with task'
}
# The hunt is green, and no race detector ran.
break_file=go-lib/flake-hunt.sh
break_from='  [ "$race" = false ] || refuse'
break_to='  true || refuse'
