# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Each setting with named values refuses any other, in one line naming the setting and its values,
# before any job runs; so does a list that is not JSON, and a test-timeout that is no duration or zero.
check() {
  run go-lib/settings.sh RACE=sometimes
  want_exit 1
  want_says 'go-lib: refused: race is not one of linux all legs off'
  run go-lib/settings.sh CACHE=write
  want_exit 1
  want_says 'go-lib: refused: cache is not one of read off'
  run go-lib/settings.sh API_NEXT=0.8.0
  want_exit 1
  want_says 'go-lib: refused: api-next is not empty or a tag such as v0.8.0 or tools/v0.8.0'
  run go-lib/settings.sh API_NEXT=v0.8
  want_exit 1
  want_says 'go-lib: refused: api-next is not empty or a tag such as v0.8.0 or tools/v0.8.0'
  run go-lib/settings.sh API_NEXT=tools/gate/v0.8.0
  want_exit 0
  run go-lib/settings.sh DEADLINE_SCALE=0.5
  want_exit 1
  want_says 'deadline-scale is not a number of 1 or more'
  run go-lib/settings.sh TEST_TIMEOUT=10
  want_exit 1
  want_says 'go-lib: refused: test-timeout is not a Go duration of h, m and s, such as 10m'
  run go-lib/settings.sh TEST_TIMEOUT=0s
  want_exit 1
  want_says 'go-lib: refused: test-timeout is zero'
  run go-lib/settings.sh 'MODULES=.'
  want_exit 1
  want_says 'go-lib: refused: modules is not a JSON list of strings'
  run go-lib/settings.sh 'OS_PR=["ubuntu-latest", 1]'
  want_exit 1
  want_says 'go-lib: refused: os-pr is not a JSON list of strings'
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
