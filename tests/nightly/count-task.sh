# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A task runs its own tests and is handed no count, so the nightly's count above 1 with a task is refused
# rather than passing a night that ran each test once.
check() {
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'OS=["ubuntu-latest"]' FUZZTIME=off COUNT=1 TASK=ci
  want_exit 0
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'OS=["ubuntu-latest"]' FUZZTIME=off COUNT=2 TASK=ci
  want_exit 1
  want_says 'go-nightly: count is 2 and task is set'
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'OS=["ubuntu-latest"]' FUZZTIME=off COUNT=3
  want_exit 0
}
break_file=go-lib/plan.sh
break_from='  [ -z "${TASK:-}" ] || [ "${COUNT:-1}" = 1 ] ||'
break_to='  true ||'
