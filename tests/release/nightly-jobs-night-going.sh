# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a first attempt that has not completed is passed over, on main and at the tag's
# commit.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  listing workflow_dispatch "$(a_run 7 10 workflow_dispatch in_progress)"
  on_main workflow_dispatch "$(a_run 8 10 workflow_dispatch queued 1 "$other")" "$(a_run 7 10 workflow_dispatch in_progress)"
  green 6
}
break_file=go-lib/release-nightly-jobs.sh
break_from='.run_attempt > 1'
break_to='.run_attempt >= 1'
