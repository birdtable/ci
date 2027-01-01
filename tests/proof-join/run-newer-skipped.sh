# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A newer run whose named jobs were all skipped tested nothing: it is passed over, and the older green one counts.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  add_run "$pr_runs" 901 test.yml pull_request "$H" 2026-05-01T11:00:00Z
  edit "$pr_runs" '.workflow_runs[0].conclusion = "failure"'
  edit "$(jobs_of 901)" '.jobs[0:3][].conclusion = "skipped"'
  find_run
  proven_by 900
  want_says 'run 901 is passed over: no named job ran in it'
}
break_file=go-lib/proof-join-run.sh
break_from='.conclusion != "skipped" and (.name'
break_to='(.name'
