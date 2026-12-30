# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh reads the newest completed run, whatever its conclusion: no older run is read
# in its place. A schedule is read when it is the newer.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  jobs_of 7 "$(a_job "$smoke" failure)"
  red_for 'run 7 (workflow_dispatch) of long-runs.yml'
  jobs_of 7 "$(a_job "$build" cancelled)"
  red_for 'has no job named'
  good
  listing schedule "$(a_run 8 10 schedule)"
  jobs_of 8 "$(a_job "$smoke")"
  green 8
}
break_file=go-lib/release-nightly-jobs.sh
break_from='sort_by([.created_at, .id]) | reverse'
break_to='sort_by([.created_at, .id])'
