# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A newer run still going is red, though it lists no named job yet.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  for now in queued in_progress; do
    new_world
    add_run "$pr_runs" 901 test.yml pull_request "$H" 2026-05-01T11:00:00Z
    edit "$pr_runs" '.workflow_runs[0] |= (.status = $now | .conclusion = null)' --arg now "$now"
    edit "$(jobs_of 901)" '.jobs |= [.[3]] | .total_count = 1'
    find_run
    refused "the newest run is not over, it is $now, and an older one does not stand in for it: https://github.com/octo/words/actions/runs/901"
  done
}
break_file=go-lib/proof-join-run.sh
break_from='[ "$state" = completed ] ||'
break_to='true ||'
