# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Each setting with named values refuses any other, in one line naming the setting and its values,
# before any job runs.
check() {
  run go-lib/settings.sh RACE=sometimes
  want_exit 1
  want_says 'go-lib: refused: race is not one of linux all off'
  run go-lib/settings.sh CACHE=write
  want_exit 1
  want_says 'go-lib: refused: cache is not one of read off'
  run go-lib/settings.sh DEADLINE_SCALE=0.5
  want_exit 1
  want_says 'deadline-scale is not a number of 1 or more'
  run go-lib/settings.sh TEST_TIMEOUT=10
  want_exit 1
  run go-lib/settings.sh 'CHECKS_OS=[]'
  want_exit 1
  want_says 'checks-os is empty'
  run go-lib/settings.sh 'LIVE_TAGS=live integration'
  want_exit 1
  want_says 'live-tags is not a comma-separated list of build tags'
  run go-lib/settings.sh 'MODULES=["."]' 'OS_PR=["ubuntu-latest"]' RACE=all CACHE=off DEADLINE_SCALE=1.5 TEST_TIMEOUT=1h30m LIVE_TAGS=live,integration
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='one_of cache "${CACHE:-read}" read off'
break_to='one_of cache "${CACHE:-read}" read off write'
