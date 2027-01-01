# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a run that looks quiet and whose gate is red, or missing, in one of the jobs that
# call go-nightly, is red, with a green night before it.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local why="run 7 (workflow_dispatch) of long-runs.yml at $other ran no unit job to its end"
  good_night
  on_main workflow_dispatch "$(a_run 7 10 workflow_dispatch completed 1 "$other")"
  quiet 7 failure
  red_for "$why (\"nightly\")"
  jobs_of 7 "$(a_job "$raw" skipped)"
  red_for "$why (\"nightly\")"
  jobs_of 7 "$(a_job "$raw" skipped)" "$(a_job "$gate")" "$(a_job "other / unit all" skipped)" "$(a_job "other / gate" cancelled)"
  red_for "$why (\"nightly\", \"other\")"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='length == 1 and .[0].conclusion == "success"'
break_to='length == 1'
