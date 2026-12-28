# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# With -count=2 a test that ran three times ran more than once: a round begun counts as a whole one.
# shellcheck source=/dev/null
. "$suite_dir/parts-ran-common.sh"

check() {
  job COUNT=2 EXTRA=1
  judge
  want_exit 1
  want_says 'ran more than once (1): example.com/a TestTwo ran 3 times for -count=2'
}
break_file=go-lib/part.sh
break_from='$rounds | ceil'
break_to='$rounds | floor'
