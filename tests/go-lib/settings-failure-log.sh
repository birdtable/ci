# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# failure-log-days: a failed test job's events are kept 3 days in a repository that is not public, and
# not at all in a public one, whose run serves its artifacts to anyone; there the input may be 0 alone.
check() {
  run go-lib/settings.sh VISIBILITY=private
  want_exit 0
  want_out failure-log-days 3
  run go-lib/settings.sh VISIBILITY=internal FAILURE_LOG_DAYS=7
  want_exit 0
  want_out failure-log-days 7
  run go-lib/settings.sh VISIBILITY=public
  want_exit 0
  want_out failure-log-days 0
  run go-lib/settings.sh VISIBILITY=public FAILURE_LOG_DAYS=0
  want_exit 0
  want_out failure-log-days 0
  run go-lib/settings.sh VISIBILITY=public FAILURE_LOG_DAYS=3
  want_exit 1
  want_says 'go-lib: refused: failure-log-days is 3, but the repository is public'
  run go-lib/settings.sh FAILURE_LOG_DAYS=3
  want_exit 1
  local bad
  for bad in 91 -1 x 2d; do
    run go-lib/settings.sh VISIBILITY=private "FAILURE_LOG_DAYS=$bad"
    want_exit 1
    want_says "go-lib: refused: failure-log-days is '$bad', which is not a whole number from 0 to 90"
  done
}
break_file=go-lib/settings.sh
break_from='[ "${VISIBILITY:-public}" != public ] || [ "$days" -eq 0 ] ||'
break_to='true ||'
