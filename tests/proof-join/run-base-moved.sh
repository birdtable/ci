# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The pull request's head has the commit's tree and did not hold its first parent: GitHub took its runs' workflow file
# from a merge with another tree, so none of them counts.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$R/compare/$P...$H?per_page=1" '.merge_base_commit.sha = $x' --arg x "$X"
  find_run
  refused "no pull request's run counts for $S: its pull request's head $H did not hold its first parent $P"
}
break_file=go-lib/proof-join-run.sh
break_from='if ! holds "$parent" "$head"; then'
break_to='if false; then'
