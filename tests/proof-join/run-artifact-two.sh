# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# Two artifacts of one wanted name are red, and so is none.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(artifact_of 900 race-1)" '.artifacts += [.artifacts[0] | .id = 9009] | .total_count = 2'
  find_run
  refused "run 900's artifact race-1 is not taken: there are 2 of that name, not one"
  new_world
  echo '{"total_count": 0, "artifacts": []}' | answer "$(artifact_of 900 race-2)"
  find_run
  refused "run 900's artifact race-2 is not taken: there are 0 of that name, not one"
  new_world
  edit "$(artifact_of 900 race-1)" '.total_count = 2'
  find_run
  refused "run 900's artifact race-1 is not taken: the list of them is not whole"
}
break_file=go-lib/proof-join-run.sh
break_from='elif length != 1 then {why: "there are'
break_to='elif length == 0 then {why: "there are'
