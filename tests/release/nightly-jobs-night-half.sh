# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a run of two jobs that call go-nightly, one quiet and one full, is no quiet night:
# red, with a green night before it.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  on_main workflow_dispatch "$(a_run 7 10 workflow_dispatch completed 1 "$other")"
  jobs_of 7 "$(a_job "$raw" skipped)" "$(a_job "$gate")" "$(a_job "other / unit all")" "$(a_job "other / gate")"
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $other ran no unit job to its end (\"nightly\")"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='all(.[]; .conclusion == "skipped")'
break_to='any(.[]; .conclusion == "skipped")'
