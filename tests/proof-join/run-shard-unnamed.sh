# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A job that differs from a named one in its matrix values alone and is not named is red, with brackets in a value
# too; a job of another name is not.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(jobs_of 900)" '.jobs[3].name = "race (3, 3)"'
  find_run
  refused 'job race (3, 3) is a shard that proofs does not name'
  new_world
  edit "$(jobs_of 900)" '.jobs[0].name = "race (1, go (new))" | .jobs[3].name = "race (2, go (old))"'
  find_run "PROOFS=$(jq -c '.[0].job = "race (1, go (new))"' <<<"$proofs")"
  refused 'job race (2, go (old)) is a shard that proofs does not name'
  new_world
  edit "$(jobs_of 900)" '.jobs[3].name = "race windows"'
  find_run
  proven_by 900
}
break_file=go-lib/proof-join-run.sh
break_from='(shape | IN($shapes[]))'
break_to='false'
