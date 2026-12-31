# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a night over two days old is red, by the time it was created: a rerun that has
# ended makes it no younger.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local why="the newest full night of long-runs.yml on main, run 6 (schedule), was created more than two days ago"
  good_night
  on_main schedule "$(a_run 6 08 schedule completed 1 "$other")"
  red_for "$why"
  on_main schedule "$(a_run 6 08 schedule completed 2 "$other")"
  red_for "$why"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='[ "$age" -le "$night_max" ] ||'
break_to='true ||'
