# shellcheck shell=bash
# What a lookup of the run that proves a tree asks GitHub, and how it reads the answers: one read-only call, a
# commit's tree, and whose run a run is. actions/tree-proof/run.sh and go-lib/proof-join-*.sh source this file;
# a run's jobs are go-lib/run-jobs.sh's. Its pages: docs/tree-proof.md and docs/proof-join.md.
#
# It makes the file err, which holds the last failed call's error, and removes it at the script's exit. REPO is
# owner/name, and GH_TOKEN a token that reads what is asked.

# Text from an input or from GitHub is shown as printable ASCII alone, cut to 100 characters, so it
# cannot carry a line break, and with it a workflow command, into the log.
shown() { printf '%s' "$1" | LC_ALL=C tr -c ' -~' '?' | head -c 100; }

err=$(mktemp)
trap 'rm -f "$err"' EXIT

# One read-only call. Its stdin is closed: a caller may read its own loop's input.
ask() { gh api "$1" 2>"$err" </dev/null; }
asked() { head -c 300 "$err" | LC_ALL=C tr -c ' -~' ' '; }

# tree_of <full commit sha> sets body to GitHub's answer for the commit and commit_tree to its tree. It returns 1
# when the call failed (asked holds why) and 2 when the answer is not that commit's or names no tree; commit_tree
# is empty then.
tree_of() {
  commit_tree=
  body=$(ask "repos/$REPO/git/commits/$1") || return 1
  commit_tree=$(jq -r --arg sha "$1" 'select(.sha == $sha) | .tree.sha // empty' <<<"$body" 2>/dev/null || true)
  [[ $commit_tree =~ ^[0-9a-f]{40}$ ]] || { commit_tree=; return 2; }
}

# run_rules is jq text put before a filter that reads a run as GitHub lists it. shown is the shell's shown, and
# not_ours says why a run is not one of $repo, on $repo's own code, of the workflow file $wf; it is null when it is.
# $list is said after the file's name, for a caller that takes more than one.
# shellcheck disable=SC2034 # read by the scripts that source this file
IFS= read -r -d '' run_rules <<'JQ' || true
def shown: tostring | gsub("[^ -~]"; "?") | .[0:100];
def not_ours($repo; $wf; $list):
  if (.id | tostring | test("^[0-9]+$") | not) then "its id is not a number"
  elif (.repository.full_name // "") != $repo then
    "it is a run of \(.repository.full_name | shown), not \($repo)"
  elif (.head_repository.full_name // "") != $repo then
    "it ran the code of a fork, \(.head_repository.full_name | shown)"
  elif (.path // "") != $wf then
    "it is a run of \(.path | shown), not \($wf)\($list)"
  elif (.html_url // "" | tostring
        | test("^https://github\\.com/" + ($repo | gsub("\\."; "\\.")) + "/actions/runs/[0-9]+$") | not) then
    "its page is not one of \($repo)'s runs"
  else null end;
JQ
