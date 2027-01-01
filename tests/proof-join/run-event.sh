# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# Of the pull request's head only a pull_request run counts, and of the commit itself only a run by hand.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$pr_runs" '.workflow_runs[0].event = "workflow_dispatch"'
  add_run "$hand_runs" 901 proofs.yml push "$S" 2026-05-01T13:00:00Z
  find_run
  refused 'run 900 does not count: a workflow_dispatch run of .github/workflows/test.yml is no proof, a pull_request run is'
  want_says 'run 901 does not count: a push run of .github/workflows/proofs.yml is no proof, a workflow_dispatch run is'
}
break_file=go-lib/proof-join-run.sh
break_from='elif .event != $event then'
break_to='elif false then'
