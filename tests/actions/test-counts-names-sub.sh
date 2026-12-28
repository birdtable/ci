# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A subtest is not listed, and its test is.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  listed "$(ev start a; ev run a TestOne; ev run a TestOne/a_value; ev pass a TestOne/a_value; ev pass a TestOne; ev pass a)" NAMES=true
  want_exit 0
  want_line 'test darwin pass example.invalid/tc/a TestOne'
  want_not_says 'a_value'
}
break_file=actions/test-counts/run.sh
break_from='contains("/") | not'
break_to='true'
