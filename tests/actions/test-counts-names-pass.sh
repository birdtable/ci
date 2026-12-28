# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A test that passed: its system, outcome, package and name on one line, on each system.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  local e
  e=$(ev start a; ev run a TestOne; ev pass a TestOne; ev pass a)
  listed "$e" NAMES=true
  want_exit 0
  want_line 'test darwin pass example.invalid/tc/a TestOne'
  listed "$e" NAMES=true RUNNER_OS=Linux
  want_line 'test linux pass example.invalid/tc/a TestOne'
  listed "$e" NAMES=true RUNNER_OS=Windows
  want_line 'test windows pass example.invalid/tc/a TestOne'
}
break_file=actions/test-counts/run.sh
break_from='>>"$output"
list_tests'
break_to='>>"$output"'
