# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# gragas: a repository that pins none passes under advisory, saying so, and is red under blocking; one
# that pins it runs fetch, then check.
check() {
  run go-lib/gragas.sh GRAGAS=advisory "HOME=$work"
  want_exit 0
  want_says 'static: gragas: the repository pins no gragas, so there is nothing to run'
  run go-lib/gragas.sh GRAGAS=blocking "HOME=$work"
  want_exit 1
  want_says 'static: gragas: gragas is blocking, and the repository pins no gragas'
  stub_cmd gragas 'echo "gragas $*"; [ "$1" = fetch ] || exit 1'
  run go-lib/gragas.sh GRAGAS=blocking "HOME=$work"
  want_exit 1
  want_says 'gragas check --plain'
  want_says 'static: gragas: the findings are above (gragas: blocking)'
}
break_file=go-lib/gragas.sh
break_from='  [ "${GRAGAS:-advisory}" = blocking ] &&'
break_to='  false &&'
