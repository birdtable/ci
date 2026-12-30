# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: the newest run being run again is red, over an older green one. A rerun of a
# run older than the one read changes nothing.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  listing workflow_dispatch "$(a_run 7 09 workflow_dispatch in_progress 2)"
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $tag is being run again (attempt 2, in_progress)"
  good
  listing schedule "$(a_run 6 08 schedule queued 3)"
  green 7
}
break_file=go-lib/release-nightly-jobs.sh
break_from='or .run_attempt > 1'
break_to='or false'
