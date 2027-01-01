# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# With no run at all the answer is red and says what to start.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  echo '{"total_count": 0, "workflow_runs": []}' | answer "$pr_runs"
  find_run
  refused "no run proves $S: start $by_hand by hand on it, and wait until it is green"
  find_run BY_HAND_WORKFLOW=
  refused "no run proves $S: start a run that counts by hand on it, and wait until it is green"
}
break_file=go-lib/proof-join-run.sh
break_from='[ -n "$run" ] ||'
break_to='true ||'
