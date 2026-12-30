# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh holds each run by its own head_sha, head_branch and event.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  local why='is not a whole list of those runs alone'
  good
  listing workflow_dispatch "$(a_run 7 09 workflow_dispatch completed 1 "$other")"
  red_for "$why"
  good
  listing workflow_dispatch "$(a_run 7 09 workflow_dispatch completed 1 "$tag" topic)"
  red_for "$why"
  good
  listing workflow_dispatch "$(a_run 7 09 pull_request)"
  red_for "$why"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='.head_sha == $sha and'
break_to='true and'
