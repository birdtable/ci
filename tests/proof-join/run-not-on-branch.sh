# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A commit that is not on the default branch is red, though a run by hand on it is green.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  add_run "$hand_runs" 901 proofs.yml workflow_dispatch "$S" 2026-05-01T13:00:00Z
  edit "$R/compare/$S...$M?per_page=1" '.merge_base_commit.sha = $x' --arg x "$X"
  find_run
  refused "the commit $S is not on main, whose tip is $M: a proof is joined for a commit of main alone"
}
break_file=go-lib/proof-join-run.sh
break_from='holds "$source" "$tip" ||'
break_to='true ||'
