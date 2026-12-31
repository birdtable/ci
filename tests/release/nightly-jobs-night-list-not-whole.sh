# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a list of main's runs that is not whole, holds a run of another branch or
# cannot be read is red.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local why="GitHub's answer for the workflow_dispatch runs of long-runs.yml on main is not a whole list" n total
  for n in 2 45; do
    total=
    good_night
    total=$n
    on_main workflow_dispatch
    red_for "$why"
  done
  total=
  good_night
  on_main workflow_dispatch "$(a_run 7 10 workflow_dispatch completed 1 "$other" topic)"
  red_for "$why"
  answer "repos/o/r/actions/workflows/long-runs.yml/runs?event=workflow_dispatch&branch=main&per_page=30" 502
  red_for "asking GitHub for the workflow_dispatch runs of long-runs.yml on main, for the jobs"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='and .total_count == (.workflow_runs | length))'
break_to=')'
