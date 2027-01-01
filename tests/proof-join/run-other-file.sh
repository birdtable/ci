# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A run of another workflow file is no proof.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$pr_runs" '.workflow_runs[0].path = ".github/workflows/other.yml"'
  find_run
  refused 'run 900 does not count: it is a run of .github/workflows/other.yml, not .github/workflows/test.yml'
}
break_file=go-lib/tree-runs.sh
break_from='elif (.path // "") != $wf then'
break_to='elif false then'
