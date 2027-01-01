# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A run on a fork's code is no proof, green as it is.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$pr_runs" '.workflow_runs[0].head_repository.full_name = "mallory/words"'
  find_run
  refused 'run 900 does not count: it ran the code of a fork, mallory/words'
}
break_file=go-lib/tree-runs.sh
break_from='elif (.head_repository.full_name // "") != $repo then'
break_to='elif false then'
