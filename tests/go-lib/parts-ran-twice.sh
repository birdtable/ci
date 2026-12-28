# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A test that ran twice in one job stands twice in the job's record, so the parts check is red for it.
# shellcheck source=/dev/null
. "$suite_dir/parts-ran-common.sh"

check() {
  job EXTRA=1
  judge
  want_exit 1
  want_says 'ran more than once (1): example.com/a TestTwo ran 2 times for -count=1'
}
break_file=go-lib/part.sh
break_from='range(($g | length) / $rounds | ceil)'
break_to='range(1)'
