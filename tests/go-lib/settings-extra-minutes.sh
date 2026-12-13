# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An extra-check's timeout is a whole number of minutes, 1 to 10: anything else is refused.
check() {
  local t
  for t in 1 10; do
    run go-lib/settings.sh 'MODULES=["."]' "EXTRA_CHECKS=[{\"task\":\"a\",\"timeout\":$t}]"
    want_exit 0
  done
  for t in 0 11 -1 5.5 '"5"' '"5m"' null true; do
    run go-lib/settings.sh 'MODULES=["."]' "EXTRA_CHECKS=[{\"task\":\"a\",\"timeout\":$t}]"
    want_exit 1
    want_says 'go-lib: refused: extra-checks holds a timeout that is not a whole number of minutes from 1 to 10'
  done
}
break_file=go-lib/lib.sh
break_from='. >= 1 and . <= ($max'
break_to='. >= 0 and . <= ($max'
