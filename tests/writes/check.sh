#!/usr/bin/env bash
# The pull_request write rule: no workflow under <root>/.github/workflows that a pull request starts
# grants a write anywhere in it: in the top level's permissions or a job's, as write-all or as any scope
# set to write. A pull request starts the file on each trigger that runs the pull request's own copy of
# it: pull_request, pull_request_target, pull_request_review, pull_request_review_comment and
# merge_group, in any form of on:. A pull request that edits a workflow runs its own edit, so a write in
# such a file is a write in the hands of the pull request's head. Each file is read with its anchors and
# aliases expanded first (explode), so an alias can hide neither a trigger nor a grant. A file a pull request does not start (push, a dispatch, workflow_call) may grant one; a
# workflow_call file's writes are the caller's grant, which this rule reads in the caller.
#
# Usage: check.sh <repository root>. Needs yq (mikefarah, v4): YQ, or yq on PATH.
# Out: one ::error line for each grant of each such file, and exit 1; otherwise a line of what it read
# and exit 0. A folder with no workflow is red: the rule must read something.
set -euo pipefail
root=${1:?usage: check.sh <repository root>}
yq=${YQ:-yq}

read_files=0
started=0
bad=0
for f in "$root"/.github/workflows/*.yml "$root"/.github/workflows/*.yaml; do
  [ -e "$f" ] || continue
  read_files=$((read_files + 1))
  rel=${f#"$root"/}
  triggers=$("$yq" 'explode(.) | .on | ((select(tag == "!!str")), (select(tag == "!!seq") | .[]), (select(tag == "!!map") | keys | .[]))' "$f")
  grep -qxE 'pull_request|pull_request_target|pull_request_review|pull_request_review_comment|merge_group' <<<"$triggers" || continue
  started=$((started + 1))
  grants=$("$yq" 'explode(.) | .. | select(tag == "!!map" and has("permissions")) | .permissions | (
    (select(tag == "!!str") | select(. == "write-all")),
    (select(tag == "!!map") | to_entries | .[] | select(.value == "write") | .key + ": write"))' "$f")
  while IFS= read -r g; do
    [ -n "$g" ] || continue
    echo "::error file=$rel,title=writes::$rel: a pull request starts it, and it grants $g: a pull request's run never holds a write"
    bad=$((bad + 1))
  done <<<"$grants"
done
if [ "$read_files" -eq 0 ]; then
  echo "::error title=writes::$root/.github/workflows holds no workflow: the rule read nothing"
  exit 1
fi
if [ "$bad" -gt 0 ]; then
  echo "writes: $bad grant(s) of a write in a workflow a pull request starts"
  exit 1
fi
echo "writes: $read_files workflows read, $started started by a pull request, none grants a write"
