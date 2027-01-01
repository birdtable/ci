# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a full night red in a named job is red, with a green one before it.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  on_main workflow_dispatch "$(a_run 7 10 workflow_dispatch completed 1 "$other")"
  full 7 failure
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $other has the job \"$smoke\" ended failure"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='sort_by([.created_at, .id]) | reverse'
break_to='sort_by([.created_at, .id])'
