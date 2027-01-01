# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A commit no pull request made is proven by a green run by hand on it, and by none when by-hand-workflow is empty.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  no_pull
  add_run "$hand_runs" 901 proofs.yml workflow_dispatch "$S" 2026-05-01T13:00:00Z
  find_run
  proven_by 901
  rm -f "$state/proof-run.json"
  find_run BY_HAND_WORKFLOW=
  refused "no run by hand counts for $S: by-hand-workflow is empty"
}
break_file=go-lib/proof-join-run.sh
break_from='if [ -z "$by_hand" ]; then'
break_to='if [ -n "$by_hand" ]; then'
