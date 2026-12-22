# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start.sh: a program killed by a signal did not start, dyld's SIGABRT among them, and what it
# printed is in the log; so did one that exits as a shell reports a signal (134), or 126 or 127. One of
# two programs that does not start is enough, and both are tried.
# shellcheck source=tests/release/common.sh
. "$suite_dir/common.sh"
check() {
  program engine 'echo "dyld: missing LC_UUID load command" >&2' 'kill -ABRT $$'
  program other 'echo other'
  start_check
  want_exit 1
  want_says '  | dyld: missing LC_UUID load command'
  want_says '::error title=go-lib::go-release: engine darwin_arm64: .tools/engine/engine does not start: run with --version, it was killed by signal 6'
  want_says '.tools/engine/other starts (--version: exit 0)'
  want_summary '.tools/engine/engine does not start'
  in_work rm .tools/engine/other

  program engine 'kill -KILL $$'
  start_check
  want_exit 1
  want_says 'it was killed by signal 9'

  program engine 'exit 134'
  start_check
  want_exit 1
  want_says 'it ended with exit code 134: killed by signal 6'

  local code
  for code in 126 127; do
    program engine "exit $code"
    start_check
    want_exit 1
    want_says "it ended with exit code $code: it could not be executed"
  done
}
break_file=go-lib/release-start.sh
break_from='  signal\ *) how='
break_to='  signal\ never) how='
