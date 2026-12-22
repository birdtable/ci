# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start.sh: a program still running when its time is up did not start, and is killed, though it
# ignores SIGALRM and SIGTERM, as a Go program may.
# shellcheck source=tests/release/common.sh
. "$suite_dir/common.sh"
check() {
  program engine "trap '' ALRM TERM" 'echo waiting' 'for _ in 1 2 3 4; do sleep 1; done' 'echo survived'
  start_check START_SECONDS=1
  want_exit 1
  want_says '  | waiting'
  want_says '.tools/engine/engine does not start: run with --version, it was still running after 1s'
  want_not_says 'survived'

  start_check START_SECONDS=soon
  want_exit 1
  want_says "START_SECONDS 'soon' is not a number of seconds"
}
break_file=go-lib/release-start.sh
break_from='    alarm $secs;'
break_to='    alarm 0;'
