# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: no run at the commit, or none that has completed, is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  green 7
  listing schedule
  listing workflow_dispatch
  red_for "no scheduled or dispatched run of long-runs.yml on main at $tag has completed"
  listing workflow_dispatch "$(a_run 7 09 workflow_dispatch queued)"
  red_for "has completed, so the jobs \"$smoke\" were not read"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='[ -n "$pick" ] ||'
break_to='true ||'
