# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# With -count=2 each test runs twice, and the parts check is green: the record counts rounds, not runs.
# shellcheck source=/dev/null
. "$suite_dir/parts-ran-common.sh"

check() {
  job COUNT=2
  judge
  want_exit 0
  want_summary '2 tests listed, 2 runs'
}
break_file=go-lib/part.sh
break_from='/ $rounds | ceil'
break_to='| ceil'
