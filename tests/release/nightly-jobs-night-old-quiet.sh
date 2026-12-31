# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a full night over two days old is red with only quiet nights after it.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  on_main schedule "$(a_run 8 10 schedule completed 1 "$other")" "$(a_run 6 08 schedule completed 1 "$other")"
  on_main workflow_dispatch "$(a_run 7 09 workflow_dispatch completed 1 "$other")"
  quiet 8
  quiet 7
  red_for "run 6 (schedule), was created more than two days ago"
  want_says "passed over run 8 (schedule)"
  want_says "passed over run 7 (workflow_dispatch)"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='[ "$age" -le "$night_max" ] ||'
break_to='[ "$age" -le 999999 ] ||'
