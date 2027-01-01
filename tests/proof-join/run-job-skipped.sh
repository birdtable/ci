# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A named job that was skipped in the newest run in which another ran is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(jobs_of 900)" '.jobs[2].conclusion = "skipped"'
  find_run
  refused "run 900 does not prove $S: job windows is skipped, not success"
}
break_file=go-lib/proof-join-run.sh
break_from='elif .[0].conclusion != "success" then'
break_to='elif false then'
