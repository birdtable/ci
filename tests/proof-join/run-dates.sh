# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A run GitHub dates in no way the check can read might be the newest: red, and not passed over.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  add_run "$pr_runs" 901 test.yml pull_request "$H" 2026-05-01T11:00:00Z
  edit "$pr_runs" '.workflow_runs[0].run_started_at = null'
  find_run
  refused "the runs of .github/workflows/test.yml at $H do not say when each was made"
}
break_file=go-lib/proof-join-run.sh
break_from='| not then error("dates")'
break_to='| not then "no date"'
