# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A newer run in which the named jobs ran and that is red, cancelled or timed out is red: the older green one does not
# stand in for it.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  for end in failure cancelled timed_out; do
    new_world
    add_run "$pr_runs" 901 test.yml pull_request "$H" 2026-05-01T11:00:00Z
    edit "$pr_runs" '.workflow_runs[0].conclusion = $end' --arg end "$end"
    find_run
    refused "the newest run in which a named job ran is $end, not success, and an older one does not stand in for it: https://github.com/octo/words/actions/runs/901"
  done
}
break_file=go-lib/proof-join-run.sh
break_from='[ "$conclusion" = success ] ||'
break_to='true ||'
