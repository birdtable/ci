# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# runner is one runs-on label, never an expression or a list; max-jobs is a whole number from 0 (no cap)
# to 256, a matrix's most legs.
check() {
  local bad
  for bad in 'ubuntu-latest, macos-latest' '${{ github.token }}' '["ubuntu-latest"]' 'a b'; do
    run go-lib/settings.sh "RUNNER=$bad"
    want_exit 1
    want_says "go-lib: refused: runner is '$bad', which is not a runs-on label"
  done
  for bad in -1 1.5 257 x; do
    run go-lib/settings.sh "MAX_JOBS=$bad"
    want_exit 1
    want_says "go-lib: refused: max-jobs is '$bad', which is not a whole number from 0 to 256"
  done
  run go-lib/settings.sh RUNNER=linux-8core-arm64 MAX_JOBS=1
  want_exit 0
  want_says 'go-lib: settings checked'
  run go-lib/settings.sh MAX_JOBS=256
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='[[ ${RUNNER:-ubuntu-latest} =~ ^[A-Za-z0-9._-]+$ ]] || refuse'
break_to='true || refuse'
