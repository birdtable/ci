# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Without names: true, as when another repository is tested, no test is named and one line says so.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  local v
  for v in NAMES=false NAMES= NAMES=yes UNSET=1; do
    listed "$(ev start a; ev run a TestOne; ev pass a TestOne; ev pass a)" "$v"
    want_exit 0
    want_line 'test-counts: names not listed: the names input is not true, as when another repository is tested'
    want_not_says 'TestOne'
  done
}
break_file=actions/test-counts/run.sh
break_from='if [ "${NAMES:-}" != true ]; then'
break_to='if false; then'
