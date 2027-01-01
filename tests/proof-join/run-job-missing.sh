# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A named job the run does not list is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(jobs_of 900)" 'del(.jobs[2]) | .total_count = 3'
  find_run
  refused "run 900 does not prove $S: job windows is not in it"
}
break_file=go-lib/proof-join-run.sh
break_from='then "job \($n) is not in it"'
break_to='then empty'
