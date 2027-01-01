# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The pull request's head has another tree than the commit, so none of its runs counts.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$R/git/commits/$H" '.tree.sha = $t' --arg t "$T2"
  find_run
  refused "no pull request's run counts for $S: its pull request's head $H has the tree $T2, not $T"
}
break_file=go-lib/proof-join-run.sh
break_from='if [ "$commit_tree" != "$tree" ]; then'
break_to='if false; then'
