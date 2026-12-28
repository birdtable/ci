# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A skipped test never reads as one that ran: a skip line and no pass line, on a red run too.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  listed "$(ev start a; ev run a TestOne; ev pass a TestOne; ev run a TestTwo; ev skip a TestTwo; ev pass a)" NAMES=true
  want_exit 1
  want_line 'test darwin skip example.invalid/tc/a TestTwo'
  want_not_says 'test darwin pass example.invalid/tc/a TestTwo'
}
break_file=actions/test-counts/run.sh
break_from='.Action == "skip") then "skip"'
break_to='.Action == "skip") then "pass"'
