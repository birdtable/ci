# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tags with task is refused: go-lib runs no go test there to pass -tags to.
check() {
  run go-lib/flake-hunt.sh TASK=list COUNT=100 TAGS=integration
  want_exit 1
  want_says 'go-flake-hunt: refused: tags is set with task'
}
# The hunt is green, and the tagged files were never built.
break_file=go-lib/flake-hunt.sh
break_from='  [ -z "${TAGS:-}" ] || refuse'
break_to='  true || refuse'
