# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The nightly's count (each test run that many times, shuffled): 1, 2 or 3, 1 when empty; anything else is refused.
check() {
  local c
  for c in 1 2 3; do
    run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'OS=["ubuntu-latest"]' FUZZTIME=off COUNT=$c
    want_exit 0
  done
  for c in 0 4 x 10; do
    run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'OS=["ubuntu-latest"]' FUZZTIME=off "COUNT=$c"
    want_exit 1
    want_says "which is not 1, 2 or 3"
  done
}
break_file=go-lib/plan.sh
break_from='=~ ^[1-3]$ ]]'
break_to='=~ ^[0-9a-z]*$ ]]'
