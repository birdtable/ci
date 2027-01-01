# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# An artifact GitHub's record gives to another run, or to another commit, is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(artifact_of 900 race-1)" '.artifacts[0].workflow_run.id = 899'
  find_run
  refused "run 900's artifact race-1 is not taken: it is not of that run and its commit"
  new_world
  edit "$(artifact_of 900 race-2)" '.artifacts[0].workflow_run.head_sha = $x' --arg x "$X"
  find_run
  refused "run 900's artifact race-2 is not taken: it is not of that run and its commit"
}
break_file=go-lib/proof-join-run.sh
break_from='if .workflow_run.id != $run.id or .workflow_run.head_sha != $run.head_sha then'
break_to='if false then'
