# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a schedule that ran deps alone, since main had not moved, is passed over.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  on_main schedule "$(a_run 8 10 schedule completed 1 "$other")" "$(a_run 6 09 schedule completed 1 "$other")"
  quiet 8
  green 6
  want_says "passed over run 8 (schedule)"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='if [ "$quiet" = true ]; then'
break_to='if false; then'
