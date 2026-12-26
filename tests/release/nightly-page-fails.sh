# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh, when GitHub fails a page of the night's jobs: red, though page 1 had printed the
# deps job's success by then, and never "no job named".
# shellcheck source=tests/release/nightly-common.sh
. "$suite_dir/nightly-common.sh"
check() {
  good
  page 7 1 '{"total_count":2,"jobs":[{"name":"nightly / deps","status":"completed","conclusion":"success"}]}'
  page 7 2 502
  red_for 'reading the jobs of run 7 of long-runs.yml: '
  want_says 'gh: Server Error (HTTP 502)'
  want_not_says 'has no job named'

  # The first page fails.
  rm "$stub/fx/repos_o_r_actions_runs_7_jobs_filter_latest_per_page_30"
  red_for 'reading the jobs of run 7 of long-runs.yml: gh: Not Found (HTTP 404)'
  want_not_says 'has no job named'
}
# gh's failure is passed over, and what it had printed is judged as if each page had been read.
break_file=go-lib/release-nightly.sh
break_from='    refuse "reading the jobs of run $1 of $NIGHTLY: $listed"'
break_to='    listed="page 1 1"$'"'\n'"'"deps completed success"'
