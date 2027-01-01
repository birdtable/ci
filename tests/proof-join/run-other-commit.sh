# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A run GitHub lists for the head, and says ran another commit, is no proof.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$pr_runs" '.workflow_runs[0].head_sha = $x' --arg x "$X"
  edit "$(artifact_of 900 race-1)" '.artifacts[0].workflow_run.head_sha = $x' --arg x "$X"
  edit "$(artifact_of 900 race-2)" '.artifacts[0].workflow_run.head_sha = $x' --arg x "$X"
  find_run
  refused "run 900 does not count: it ran $X, not $H"
}
break_file=go-lib/proof-join-run.sh
break_from='if .head_sha != $at then'
break_to='if false then'
