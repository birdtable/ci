# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a night being run again is red, with a green one before it: on main and at the
# tag's commit.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  on_main workflow_dispatch "$(a_run 7 10 workflow_dispatch in_progress 2 "$other")"
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $other is being run again (attempt 2, in_progress)"
  want_says "Wait for it to end"
  good_night
  listing workflow_dispatch "$(a_run 7 10 workflow_dispatch queued 3)"
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $tag is being run again (attempt 3, queued)"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='or .run_attempt > 1'
break_to='or false'
