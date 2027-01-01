# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A list of runs that ends before every run is read is red: the one left out could be the newest.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$pr_runs" '.total_count = 2'
  find_run
  refused "the list of the runs of .github/workflows/test.yml at $H ends before every run is read: GitHub counts 2 and lists 1"
  new_world
  edit "$pr_runs" '.total_count = 101 | .workflow_runs = [range(101) as $i | .workflow_runs[0]]'
  find_run
  refused 'ends before every run is read: GitHub counts 101 and lists 101'
}
break_file=go-lib/proof-join-run.sh
break_from='.total_count != (.workflow_runs | length) or '
break_to=''
