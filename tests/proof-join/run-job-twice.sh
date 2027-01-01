# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# Two jobs of one named name are red: one of them could be another workflow's.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(jobs_of 900)" '.jobs[3].name = "windows"'
  find_run
  refused "run 900 does not prove $S: job windows is in it 2 times"
}
break_file=go-lib/proof-join-run.sh
break_from='elif length > 1 then "job'
break_to='elif false then "job'
