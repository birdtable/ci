#!/usr/bin/env bash
# proof-join-again: the second look at the proving run, after its artifacts are on disk. A run that was started again
# in between may have uploaded others, so it is red unless it is the same attempt, over and green. Its page:
# docs/proof-join.md.
#
# In (environment): REPO (owner/name), STATE (the folder with go-lib/proof-join-run.sh's proof-run.json), GH_TOKEN
# (reads actions).
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/proof-join-lib.sh
. "$here/proof-join-lib.sh"
# shellcheck source=go-lib/tree-runs.sh
. "$here/tree-runs.sh"

[[ ${REPO:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || refuse "the repository is not owner/name"
first=$(jq -c '.' "${STATE:-}/proof-run.json" 2>/dev/null) || refuse "there is no run to look at again"
id=$(jq -r '.run' <<<"$first")
[[ $id =~ ^[0-9]+$ ]] || refuse "there is no run to look at again"
get "repos/$REPO/actions/runs/$id" "run $id" "actions: read"
why=$(jq -r --argjson first "$first" "$run_rules"'
  not_ours($repo; $first.workflow; "")
  // if .id != $first.run then "GitHub answered for run \(.id | shown)"
     elif .run_attempt != $first.attempt then "it is at attempt \(.run_attempt | shown), and attempt \($first.attempt) was read: it was started again"
     elif .status != "completed" or .conclusion != "success" then "it is \(.status | shown), \(.conclusion | shown)"
     elif .head_sha != $first.head then "it ran \(.head_sha | shown), not \($first.head)"
     else "same" end' --arg repo "$REPO" <<<"$body" 2>/dev/null) || refuse "GitHub's answer for run $id could not be read"
# jq ends 0 on an empty text too, and prints nothing: only its own word says that nothing moved.
[ -n "$why" ] || refuse "GitHub's answer for run $id is empty"
[ "$why" = same ] || refuse "run $id is no longer the run that was read: $why"
say "run $id is still at attempt $(jq -r '.attempt' <<<"$first"), and green"
