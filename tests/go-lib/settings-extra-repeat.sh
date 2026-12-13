# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An extra-check's repeat is go-nightly's alone, and a whole number from 1 to 10: anything else is refused.
check() {
  local t
  for t in 1 10; do
    run go-lib/settings.sh NIGHTLY=true 'MODULES=["."]' "EXTRA_CHECKS=[{\"task\":\"a\",\"repeat\":$t}]"
    want_exit 0
  done
  for t in 0 11 -1 5.5 '"3"' null true; do
    run go-lib/settings.sh NIGHTLY=true 'MODULES=["."]' "EXTRA_CHECKS=[{\"task\":\"a\",\"repeat\":$t}]"
    want_exit 1
    want_says 'go-lib: refused: extra-checks holds a repeat that is not a whole number from 1 to 10'
  done
  run go-lib/settings.sh 'MODULES=["."]' 'EXTRA_CHECKS=[{"task":"a","repeat":2}]'
  want_exit 1
  want_says 'go-lib: refused: extra-checks holds repeat, which only go-nightly.yml takes'
}
break_file=go-lib/lib.sh
break_from='. == floor and . >= 1 and . <= 10)'
break_to='. == floor and . >= 0 and . <= 99)'
