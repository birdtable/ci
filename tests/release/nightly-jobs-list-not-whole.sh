# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a list of runs that is not whole, or cannot be read, is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  local why='is not a whole list of those runs alone'
  good
  answer "$(list_path schedule)" "{\"total_count\":101,\"workflow_runs\":[$(a_run 6 08 schedule)]}"
  red_for "$why"
  good
  answer "$(list_path schedule)" ''
  red_for "$why"
  good
  answer "$(list_path schedule)" 502
  red_for "asking GitHub for the schedule runs of long-runs.yml on main at $tag"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='and .total_count == (.workflow_runs | length))'
break_to=')'
