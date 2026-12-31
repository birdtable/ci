# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": no run on main at all, or quiet ones alone, is red.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local why="no scheduled or dispatched run of long-runs.yml on main is a full night that has completed"
  good_night
  on_main schedule
  red_for "$why"
  want_says "No night was judged"
  on_main schedule "$(a_run 6 09 schedule completed 1 "$other")"
  quiet 6
  red_for "$why"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='refuse "no scheduled or dispatched run of $file on main is'
break_to='exit 0; : "no scheduled or dispatched run of $file on main is'
