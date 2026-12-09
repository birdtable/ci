# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Every test passed: green, with one summary line that says the race detector was on.
check() {
  put ev.json 'not json, a line a task printed' '{"Action":"pass","Package":"ex.com/a","Test":"TestA"}' '{"Action":"pass","Package":"ex.com/a"}'
  run go-lib/counts.sh CI_TEST_JSON=ev.json STATUS=0 RACE=true JOB=race
  want_exit 0
  want_says 'tests: 1 passed, 0 failed, 0 skipped (race on)'
  want_summary 'race: tests: 1 passed, 0 failed, 0 skipped (race on)'
}
break_file=go-lib/counts.sh
break_from='[ "${RACE:-false}" = true ] && race=on'
break_to=':'
