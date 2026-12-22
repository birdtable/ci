# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The tests are named one way: task with test, with find-task, or with both, is refused.
check() {
  stub_cmd task 'echo TestA'
  run go-lib/flake-hunt.sh TASK=list COUNT=100 'TEST=^TestA$'
  want_exit 1
  want_says 'go-flake-hunt: refused: test and task are both set: name the tests one way'

  run go-lib/flake-hunt.sh TASK=list COUNT=100 FIND_TASK=flaky
  want_exit 1
  want_says 'go-flake-hunt: refused: find-task and task are both set: name the tests one way'

  run go-lib/flake-hunt.sh TASK=list COUNT=100 FIND_TASK=flaky 'TEST=^TestA$'
  want_exit 1
  want_says 'go-flake-hunt: refused: test and find-task are both set: name the tests one way'
}
# The task runs, and the pattern beside it is never read.
break_file=go-lib/flake-hunt.sh
break_from='[ -n "${TASK:-}" ] && [ -n "${TEST:-}${FIND_TASK:-}" ] && refuse'
break_to='false && refuse'
