# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# Only the one merged pull request whose merge commit is the commit gives a head: none, one that only holds the commit,
# or two give none. A list GitHub does not give is red, and not none.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  no_pull
  find_run
  refused "no pull request's run counts for $S: 0 merged pull requests name it as their merge commit, not one"
  new_world
  edit "$pulls" '.[0].merge_commit_sha = $x' --arg x "$X"
  find_run
  refused "no pull request's run counts for $S: 0 merged pull requests"
  new_world
  edit "$pulls" '. + .'
  find_run
  refused "no pull request's run counts for $S: 2 merged pull requests"
  new_world
  add_run "$hand_runs" 901 proofs.yml workflow_dispatch "$S" 2026-05-01T13:00:00Z
  down "$pulls"
  find_run
  refused "could not ask GitHub for the pull requests of $S, which takes pull-requests: read"
}
break_file=go-lib/proof-join-run.sh
break_from='select(.merge_commit_sha == $source and .merged_at != null)'
break_to='select(.merged_at != null)'
